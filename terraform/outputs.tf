output "bucket_name" {
  description = "index.html のアップロード先"
  value       = aws_s3_bucket.site.id
}

output "distribution_id" {
  description = "キャッシュ無効化に使う CloudFront ディストリビューション ID"
  value       = aws_cloudfront_distribution.site.id
}

output "url" {
  description = "公開 URL"
  value       = "https://${aws_cloudfront_distribution.site.domain_name}/"
}
