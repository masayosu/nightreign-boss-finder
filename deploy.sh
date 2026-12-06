#!/usr/bin/env bash
# ナイトレイン 夜ボス予測を S3 + CloudFront (OAC) で公開する
#
# 初回:   python3 build.py && BUCKET=my-nightreign-boss ./deploy.sh
# 更新:   BUCKET=my-nightreign-boss DIST_ID=E123ABC ./deploy.sh
#
# バケットは非公開のまま、CloudFront からだけ読めるようにする（HTTPS で配信）。
set -euo pipefail

BUCKET="${BUCKET:?BUCKET を指定してください}"
REGION="${REGION:-ap-northeast-1}"
FILE="${FILE:-dist/index.html}"
DIST_ID="${DIST_ID:-}"

upload() {
  # 日本語が化けないよう charset を明示。更新が早く届くようキャッシュは短め
  aws s3 cp "$FILE" "s3://$BUCKET/index.html" \
    --content-type "text/html; charset=utf-8" \
    --cache-control "public, max-age=300"
}

# ---- 更新だけ ----
if [[ -n "$DIST_ID" ]]; then
  upload
  aws cloudfront create-invalidation --distribution-id "$DIST_ID" \
    --paths "/" "/index.html" --query 'Invalidation.Id' --output text
  echo "更新しました"
  exit 0
fi

# ---- 1. バケット（非公開） ----
if ! aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
  if [[ "$REGION" == "us-east-1" ]]; then
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION"
  else
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
      --create-bucket-configuration LocationConstraint="$REGION"
  fi
fi
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

# ---- 2. アップロード ----
upload

# ---- 3. Origin Access Control ----
OAC_NAME="${BUCKET}-oac"
OAC_ID=$(aws cloudfront list-origin-access-controls \
  --query "OriginAccessControlList.Items[?Name=='${OAC_NAME}'].Id | [0]" --output text)
if [[ -z "$OAC_ID" || "$OAC_ID" == "None" ]]; then
  OAC_ID=$(aws cloudfront create-origin-access-control \
    --origin-access-control-config \
    "Name=${OAC_NAME},SigningProtocol=sigv4,SigningBehavior=always,OriginAccessControlOriginType=s3" \
    --query 'OriginAccessControl.Id' --output text)
fi

# ---- 4. CloudFront ディストリビューション ----
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/dist.json" <<EOF
{
  "CallerReference": "${BUCKET}-$(date +%s)",
  "Comment": "${BUCKET}",
  "Enabled": true,
  "DefaultRootObject": "index.html",
  "HttpVersion": "http2and3",
  "PriceClass": "PriceClass_200",
  "Origins": {
    "Quantity": 1,
    "Items": [{
      "Id": "s3",
      "DomainName": "${BUCKET}.s3.${REGION}.amazonaws.com",
      "OriginAccessControlId": "${OAC_ID}",
      "S3OriginConfig": { "OriginAccessIdentity": "" }
    }]
  },
  "DefaultCacheBehavior": {
    "TargetOriginId": "s3",
    "ViewerProtocolPolicy": "redirect-to-https",
    "CachePolicyId": "658327ea-f89d-4fab-a63d-7e88639e58f6",
    "Compress": true,
    "AllowedMethods": { "Quantity": 2, "Items": ["GET", "HEAD"] }
  }
}
EOF
read -r DIST_ID DIST_ARN DIST_DOMAIN < <(aws cloudfront create-distribution \
  --distribution-config "file://$TMP/dist.json" \
  --query 'Distribution.[Id,ARN,DomainName]' --output text)

# ---- 5. バケットポリシー（このディストリビューションからの読み取りだけ許可） ----
cat > "$TMP/policy.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "AllowCloudFrontRead",
    "Effect": "Allow",
    "Principal": { "Service": "cloudfront.amazonaws.com" },
    "Action": "s3:GetObject",
    "Resource": "arn:aws:s3:::${BUCKET}/*",
    "Condition": { "StringEquals": { "AWS:SourceArn": "${DIST_ARN}" } }
  }]
}
EOF
aws s3api put-bucket-policy --bucket "$BUCKET" --policy "file://$TMP/policy.json"

echo
echo "公開URL:  https://${DIST_DOMAIN}/   （反映まで数分かかります）"
echo "次回の更新: BUCKET=${BUCKET} DIST_ID=${DIST_ID} ./deploy.sh"
