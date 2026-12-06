terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # state は既存の state 用バケットに置く。ロックは S3 ネイティブ
  backend "s3" {
    bucket       = "msys.terraform-state-prod"
    key          = "nightreign-boss-finder/terraform.tfstate"
    region       = "ap-northeast-1"
    use_lockfile = true
  }
}
