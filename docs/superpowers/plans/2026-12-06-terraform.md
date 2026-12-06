# 配信インフラの Terraform 化 実装計画

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `deploy.sh` が作った S3 + CloudFront を Terraform に import して管理し、`deploy.sh` はアップロードとキャッシュ無効化だけにする。

**Architecture:** `terraform/` に 4 リソースの定義と、一度だけ使う `import` ブロックを置く。state は既存の S3 バケットに置く。`deploy.sh` は `terraform output` からバケット名とディストリビューション ID を読む。

**Tech Stack:** Terraform v1.15.8、hashicorp/aws provider、AWS CLI、bash

**Spec:** `docs/superpowers/specs/2026-12-06-terraform-design.md`

## Global Constraints

- AWS profile `masayosu`、リージョン `ap-northeast-1`、アカウント `807491366445`
- state：バケット `msys.terraform-state-prod`、key `nightreign-boss-finder/terraform.tfstate`、`use_lockfile = true`
- 既存のリソース
  - バケット `nightreign-boss-finder-807491366445`
  - OAC `E8PA8ET1JQXOX`（名前 `nightreign-boss-finder-807491366445-oac`）
  - ディストリビューション `E1JOOFCGH9FAB4`（`d38oic23z4w4eu.cloudfront.net`）
- ディストリビューションの設定値（今動いているものと同じにする）
  - `PriceClass_200`、`http2and3`、`is_ipv6_enabled = true`、`default_root_object = "index.html"`
  - viewer は `redirect-to-https`、キャッシュポリシー `658327ea-f89d-4fab-a63d-7e88639e58f6`（CachingOptimized）、`compress = true`
  - allowed / cached methods は GET, HEAD、証明書は CloudFront のデフォルト
- import が終わったあと、`terraform plan` で replace（作り直し）が出てはいけない。公開中のサイトを止めない
- 独自ドメイン関係のリソースと変数は作らない。`index.html` は Terraform で管理しない
- コメントとドキュメントは日本語で書く。コミットメッセージも日本語で書く

## Review Focus

- `terraform plan` がディストリビューションの in-place 変更を出した場合：apply する前に差分の中身を読み、定義のほうを今の値に合わせて差分を 0 にする（Task 1 Step 4）
- バケットポリシーの `AWS:SourceArn` が、import したディストリビューションの ARN を指していること（Task 1 Step 4 の差分 0 で確認する）
- Terraform を初期化していない状態で `deploy.sh` を実行した場合：わかりやすいメッセージを出して止まり、アップロードしない（Task 2 Step 3）
- 日本語の HTML の charset：アップロード後も `text/html; charset=utf-8` で返る（Task 2 Step 4）
- state ファイルを誤ってコミットしないこと：`.gitignore` に `.terraform/` と `*.tfstate*` を入れる（Task 1 Step 6）

---

### Task 1: Terraform 定義を書いて既存リソースを import する

**Files:**
- Create: `terraform/versions.tf`（`terraform` ブロック、`required_providers`、S3 backend）
- Create: `terraform/main.tf`（provider と 5 リソース：`aws_s3_bucket.site`、`aws_s3_bucket_public_access_block.site`、`aws_cloudfront_origin_access_control.site`、`aws_cloudfront_distribution.site`、`aws_s3_bucket_policy.site`）
- Create: `terraform/imports.tf`（`import` ブロック 5 つ。Step 5 で削除する）
- Create: `terraform/outputs.tf`
- Create: `terraform/.terraform.lock.hcl`（`terraform init` で生成される）
- Modify: `.gitignore`

**Interfaces:**
- Produces: `terraform -chdir=terraform output -raw bucket_name` → `nightreign-boss-finder-807491366445`、`distribution_id` → `E1JOOFCGH9FAB4`、`url` → `https://d38oic23z4w4eu.cloudfront.net/`

- [ ] **Step 1: 定義を書く**

`var.bucket_name` のデフォルトは `nightreign-boss-finder-807491366445` にする。

import の ID は次のとおり。
- バケット、パブリックアクセスのブロック、バケットポリシー：バケット名
- OAC：`E8PA8ET1JQXOX`
- ディストリビューション：`E1JOOFCGH9FAB4`

バケットポリシーは `deploy.sh` のものと同じ内容にする。`cloudfront.amazonaws.com` に `s3:GetObject` を許し、`AWS:SourceArn` を `aws_cloudfront_distribution.site.arn` にする。

- [ ] **Step 2: 初期化**

Run: `AWS_PROFILE=masayosu terraform -chdir=terraform init`
Expected: `Terraform has been successfully initialized!`

- [ ] **Step 3: フォーマットと検証**

Run: `terraform -chdir=terraform fmt -check && terraform -chdir=terraform validate`
Expected: `Success! The configuration is valid.`

- [ ] **Step 4: plan で差分が 0 であることを確認する**

Run: `AWS_PROFILE=masayosu terraform -chdir=terraform plan`
Expected: `Plan: 5 to import, 0 to add, 0 to change, 0 to destroy.`

change が 1 以上の場合は、差分の中身を読んで定義を今の値に合わせ、0 になるまで直す。タグなど、provider が付けるデフォルト値だけの無害な in-place 変更は残ってもよい。その場合は、内容をユーザーに見せて了承を得る。replace が出たら必ず止める。

- [ ] **Step 5: import する**

ユーザーの確認を取ってから実行する（state の作成は外部への書き込み）。

Run: `AWS_PROFILE=masayosu terraform -chdir=terraform apply`
Expected: `Apply complete! Resources: 5 imported, 0 added, 0 changed, 0 destroyed.`

終わったら `terraform/imports.tf` を削除し、もう一度 plan を実行する。
Expected: `No changes. Your infrastructure matches the configuration.`

- [ ] **Step 6: `.gitignore` に追加する**

追加するのは `terraform/.terraform/`、`*.tfstate`、`*.tfstate.*`。

Run: `git status --short terraform`
Expected: `.terraform/` が出ない

- [ ] **Step 7: コミットする**

```bash
git add .gitignore terraform/ docs/superpowers/
git commit -m "feat(terraform): 配信インフラを Terraform で管理する"
```

### Task 2: deploy.sh をアップロード専用にし、README を直す

**Files:**
- Modify: `deploy.sh`（全体を書き換える）
- Modify: `README.md`（「ビルドとデプロイ」の節）

**Interfaces:**
- Consumes: Task 1 の outputs `bucket_name`、`distribution_id`

- [ ] **Step 1: deploy.sh を書き換える**

使い方は `AWS_PROFILE=masayosu ./deploy.sh` だけにする。

`terraform -chdir=terraform output -raw` でバケット名とディストリビューション ID を読み、次の 2 つを行う。
- `aws s3 cp` でアップロードする。`--content-type "text/html; charset=utf-8"`、`--cache-control "public, max-age=300"` は今の値のまま
- `/` と `/index.html` のキャッシュを無効化する

バケットの作成から OAC・ディストリビューション・ポリシーの作成までの処理は削除する。

- [ ] **Step 2: README を直す**

手順は次の 3 つにする。
1. `python3 build.py`
2. インフラを変えるときは `AWS_PROFILE=masayosu terraform -chdir=terraform apply`
3. `AWS_PROFILE=masayosu ./deploy.sh`

構成の表に `terraform/` を足す。

- [ ] **Step 3: output が読めないときに止まることを確認する**

Run: `mv terraform/.terraform /private/tmp/claude-501/s/735782203867/scratchpad/tf-bak && AWS_PROFILE=masayosu ./deploy.sh; echo "exit=$?"; mv /private/tmp/claude-501/s/735782203867/scratchpad/tf-bak terraform/.terraform`
Expected: `exit=` が 0 以外で、`aws s3 cp` が実行されていない。`upload:` の行が出ない

- [ ] **Step 4: 実際にデプロイして確認する**

Run: `python3 build.py && AWS_PROFILE=masayosu ./deploy.sh`
Expected: `upload: dist/index.html to s3://nightreign-boss-finder-807491366445/index.html` と、無効化の ID が出る

Run: `curl -s -o /dev/null -w '%{http_code} %{content_type}\n' https://d38oic23z4w4eu.cloudfront.net/`
Expected: `200 text/html; charset=utf-8`

- [ ] **Step 5: コミットする**

```bash
git add deploy.sh README.md
git commit -m "refactor(deploy): deploy.sh をアップロードとキャッシュ無効化だけにする"
```
