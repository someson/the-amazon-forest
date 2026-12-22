terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Partial backend configuration. The values live in backend.hcl, which is
  # git-ignored because it names the state bucket (an S3 bucket name is
  # globally unique, so it identifies this account).
  #
  # Initialise with:
  #   cp infra/backend.hcl.example infra/backend.hcl   # then edit the bucket name
  #   terraform -chdir=infra init -backend-config=backend.hcl
  #
  # Terraform 1.10 and newer use S3's native conditional-write locking
  # (use_lockfile = true), so no DynamoDB table is needed.
  backend "s3" {}
}

provider "aws" {
  region = var.region

  # Every taggable resource gets the project's tags. In a shared account this
  # is not decoration: it is what makes our share of the bill attributable and
  # what keeps the teardown script from touching somebody else's resource.
  default_tags {
    tags = local.tags
  }
}

# The AWS/Billing metrics (EstimatedCharges) are published in us-east-1 only.
# A budget alarm on them would fire for the whole shared account, so it is
# not used — the tag-filtered budget notification is the guardrail instead.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}
