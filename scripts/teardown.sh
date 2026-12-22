#!/usr/bin/env bash
# Tears the environment down without touching anything that belongs to another
# student.
#
# Terraform owns every resource, so `terraform destroy` is the teardown: it
# knows the dependency order (instance before Elastic IP, database before
# subnets) and touches only what is in our state. Everything else here is
# read-only, apart from the optional database snapshot.
#
# Usage:
#   scripts/teardown.sh [--keep-data] [profile]
#
#   --keep-data   take a manual snapshot of the database first. The instance
#                 itself is still destroyed; the snapshot survives, and its
#                 storage keeps billing until it is deleted.
#
# Terraform shows the plan and asks for confirmation before destroying.

set -euo pipefail

PROFILE=cybersteps
KEEP_DATA=0
for arg in "$@"; do
  case "$arg" in
    --keep-data) KEEP_DATA=1 ;;
    -*) echo "Unknown option: ${arg}" >&2; exit 2 ;;
    *) PROFILE="$arg" ;;
  esac
done

# Exported, so that Terraform uses the same account as the AWS CLI.
export AWS_PROFILE="$PROFILE"
export AWS_REGION="${AWS_REGION:-eu-central-1}"
OWNER="${LS_OWNER:-vladi}"
INFRA="$(cd "$(dirname "$0")/../infra" && pwd)"

echo "==> Profile ${PROFILE}, region ${AWS_REGION}, owner tag ${OWNER}"

if [ "$KEEP_DATA" -eq 1 ]; then
  echo "==> 1/3 Taking a snapshot of the database..."
  ids=$(aws rds describe-db-instances \
    --query "DBInstances[?TagList[?Key=='Owner' && Value=='${OWNER}']].DBInstanceIdentifier" \
    --output text)
  # Asked to keep the data but found none: stop rather than destroy it.
  if [ -z "$ids" ]; then
    echo "    no database with the tag Owner=${OWNER}; run without --keep-data" >&2
    exit 1
  fi
  for id in $ids; do
    snapshot="${id}-teardown-$(date +%Y%m%d%H%M%S)"
    aws rds create-db-snapshot --db-instance-identifier "$id" \
      --db-snapshot-identifier "$snapshot" --tags "Key=Owner,Value=${OWNER}" >/dev/null
    aws rds wait db-snapshot-available --db-snapshot-identifier "$snapshot"
    echo "    saved ${snapshot}"
  done
else
  echo "==> 1/3 No snapshot requested: the database is destroyed with its data"
fi

echo "==> 2/3 Destroying the Terraform-managed resources..."
terraform -chdir="$INFRA" destroy -var "owner=${OWNER}"

echo "==> 3/3 Still tagged as ours (KMS keys stay listed until their deletion window ends):"
aws resourcegroupstaggingapi get-resources \
  --tag-filters "Key=Owner,Values=${OWNER}" \
  --query "ResourceTagMappingList[].ResourceARN" --output text | tr '\t' '\n'

cat <<'EOT'

==> Done. The state bucket is not managed by Terraform and still exists. It is
    versioned, so `aws s3 rb --force` fails on it: empty it with "Empty" in the
    S3 console, then delete it.
EOT
