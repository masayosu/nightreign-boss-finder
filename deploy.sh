#!/usr/bin/env bash
# dist/index.html を S3 にアップロードし、CloudFront のキャッシュを無効化する
#
#   python3 build.py && AWS_PROFILE=masayosu ./deploy.sh
#
# バケットや CloudFront などのインフラは terraform/ で管理する。
# アップロード先とディストリビューション ID は terraform output から読む。
set -euo pipefail

cd "$(dirname "$0")"
FILE="${FILE:-dist/index.html}"

tf_output() {
  terraform -chdir=terraform output -raw "$1"
}

if ! BUCKET=$(tf_output bucket_name) || ! DIST_ID=$(tf_output distribution_id); then
  echo "terraform output を読めませんでした。先に terraform -chdir=terraform init を実行してください" >&2
  exit 1
fi

# 日本語が化けないよう charset を明示。更新が早く届くようキャッシュは短め
aws s3 cp "$FILE" "s3://$BUCKET/index.html" \
  --content-type "text/html; charset=utf-8" \
  --cache-control "public, max-age=300"

aws cloudfront create-invalidation --distribution-id "$DIST_ID" \
  --paths "/" "/index.html" --query 'Invalidation.Id' --output text

echo "更新しました: $(tf_output url)"
