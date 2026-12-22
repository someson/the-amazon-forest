#!/usr/bin/env bash
# Creates the S3 bucket that holds the Terraform state.
#
# Terraform cannot create its own backend, so this runs once, before the
# first `terraform init`. Everything it creates is tagged, so the teardown
# script can recognise it — important in an account shared with the cohort.
#
# Usage:
#   scripts/bootstrap-state.sh [profile]
#
# Example:
#   scripts/bootstrap-state.sh cybersteps

set -euo pipefail

PROFILE="${1:-cybersteps}"
REGION="${AWS_REGION:-eu-central-1}"
PREFIX="${LS_PREFIX:-ls-vladi}"

ACCOUNT_ID=$(aws sts get-caller-identity --profile "$PROFILE" --query Account --output text)
BUCKET="${PREFIX}-tfstate-${ACCOUNT_ID}"

echo "==> Account ${ACCOUNT_ID}, region ${REGION}"
echo "==> State bucket: ${BUCKET}"

if aws s3api head-bucket --bucket "$BUCKET" --profile "$PROFILE" >/dev/null 2>&1; then
  echo "    bucket already exists, nothing to do"
else
  echo "==> Creating the bucket..."
  aws s3api create-bucket \
    --bucket "$BUCKET" \
    --region "$REGION" \
    --profile "$PROFILE" \
    --create-bucket-configuration LocationConstraint="$REGION"

  echo "==> Blocking public access..."
  aws s3api put-public-access-block \
    --bucket "$BUCKET" \
    --profile "$PROFILE" \
    --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

  echo "==> Enabling versioning (a corrupted state file must be recoverable)..."
  aws s3api put-bucket-versioning \
    --bucket "$BUCKET" \
    --profile "$PROFILE" \
    --versioning-configuration Status=Enabled

  echo "==> Encrypting with SSE-S3..."
  aws s3api put-bucket-encryption \
    --bucket "$BUCKET" \
    --profile "$PROFILE" \
    --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

  echo "==> Tagging..."
  aws s3api put-bucket-tagging \
    --bucket "$BUCKET" \
    --profile "$PROFILE" \
    --tagging "TagSet=[{Key=Project,Value=learningsteps},{Key=Owner,Value=${PREFIX#ls-}},{Key=Environment,Value=dev},{Key=ManagedBy,Value=terraform}]"
fi

echo
echo "==> Write infra/backend.hcl (the values below are already correct):"
cat <<EOF
bucket = "${BUCKET}"
key    = "learningsteps/dev.tfstate"
region = "${REGION}"

encrypt = true

# Terraform 1.10 and newer lock the state with S3's native conditional writes.
use_lockfile = true
EOF

echo
echo "==> Next:"
echo "    cp infra/backend.hcl.example infra/backend.hcl"
echo "    terraform -chdir=infra init -backend-config=backend.hcl"
