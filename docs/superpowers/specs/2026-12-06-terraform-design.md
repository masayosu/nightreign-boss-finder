# 配信インフラを Terraform で管理する

## 目的

`deploy.sh` が AWS CLI で作っている配信インフラ（S3 + CloudFront）を Terraform で管理する。
将来、独自ドメインを付けるなどの拡張をするときに、構成をコードで足せるようにしておくための準備。

## やること / やらないこと

- やること
  - 次の 4 つを Terraform で管理する。今動いているリソースを import し、作り直さない（URL `d38oic23z4w4eu.cloudfront.net` は変えない）
    - S3 バケット（パブリックアクセスのブロックも含む）
    - OAC
    - CloudFront ディストリビューション
    - バケットポリシー
  - `deploy.sh` を、アップロードとキャッシュ無効化だけをするスクリプトにする。バケット名とディストリビューション ID は `terraform output` から読む
- やらないこと
  - 独自ドメイン（ACM 証明書・Route 53・CloudFront の別名）は今回は作らない。そのための空の変数も置かない
  - `index.html` を Terraform で管理しない
- 失敗とみなすこと
  - import したあと、`terraform plan` でリソースの作り直し（replace）が出る
  - 公開中のサイトが止まる

## 方式の検討

| 案 | 内容 | 判断 |
|---|---|---|
| A. インフラは Terraform、アップロードはスクリプト | 4 リソースを import する。HTML の更新は短いスクリプトで行う | **採用**（ユーザーが選んだ） |
| B. アップロードまで Terraform | `aws_s3_object` で HTML も管理する。キャッシュ無効化は `local-exec` で行う | HTML を直すたびに plan と apply が必要で、キャッシュ無効化も無理やりになる |
| C. Terraform で作り直す | A と同じ構成だが、既存のリソースは消す | URL が変わり、作ったばかりのリソースを消す手間がかかる。得がない |

## 決めたこと

- 置き場所：`terraform/`（Claude が決めた）
- state：既存の `msys.terraform-state-prod` に置く。key は `nightreign-boss-finder/terraform.tfstate`。ロックは S3 ネイティブ（`use_lockfile = true`）（Claude が決めた。ユーザーの了承は取っていない）
- AWS：profile `masayosu`、リージョン `ap-northeast-1`
- import は設定ファイルの `import` ブロックで行う。import が終わったら削除する
- 設定値は今動いているものに合わせ、plan の差分が出ないようにする
  - `PriceClass_200`、`http2and3`、HTTPS へのリダイレクト、CachingOptimized ポリシー、圧縮あり
- `.terraform.lock.hcl` はコミットする。`.terraform/` と state ファイルは `.gitignore` に入れる
- README の「ビルドとデプロイ」を `terraform apply` と `./deploy.sh` の手順に書き換える

## 作る人に任せること

- provider のバージョン指定の仕方
- ファイルの分け方（`main.tf` などの構成）
