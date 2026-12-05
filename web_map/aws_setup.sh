#!/usr/bin/env bash
# One-time AWS setup: create the public-read bucket for the pond map.
# Reads AWS_REGION and SITE_BUCKET from web_map/local.env.
# Run from anywhere: web_map/aws_setup.sh
set -euo pipefail

cd "$(dirname "$0")"
set -a
source local.env
set +a
export AWS_DEFAULT_REGION="$AWS_REGION"

# us-east-1 rejects an explicit LocationConstraint
if [ "$AWS_REGION" = us-east-1 ]; then
    aws s3api create-bucket --bucket "$SITE_BUCKET" > /dev/null
else
    aws s3api create-bucket --bucket "$SITE_BUCKET" \
        --create-bucket-configuration LocationConstraint="$AWS_REGION" > /dev/null
fi

# Allow a public bucket policy; keep object ACLs blocked
aws s3api put-public-access-block --bucket "$SITE_BUCKET" \
    --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=false,RestrictPublicBuckets=false

# Anyone may read the bucket's objects
aws s3api put-bucket-policy --bucket "$SITE_BUCKET" --policy "{
  \"Version\": \"2012-10-17\",
  \"Statement\": [{
    \"Sid\": \"PublicRead\",
    \"Effect\": \"Allow\",
    \"Principal\": \"*\",
    \"Action\": \"s3:GetObject\",
    \"Resource\": \"arn:aws:s3:::$SITE_BUCKET/*\"
  }]
}"

echo "Created s3://$SITE_BUCKET; run make deploy-map to upload the map"
