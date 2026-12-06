# nightreign-boss-finder

エルデンリング ナイトレインの出撃中に見えたもの（夜の王、地変、出撃地点、1日目の夜ボス、拠点の敵など）を入力すると、地図パターンを絞り込み、2日目の夜ボスと夜の王を予測するツールです。

- 生成物は `dist/index.html` 1枚（データ埋め込み・ライブラリなし）
- 対象：本編の通常出撃 320 パターン（深き夜限定・DLC のパターンは未収録）

## 構成

```
src/template.html   画面とロジック（__DATA__ にパターンデータが入る）
data/patterns.csv   元データ（リポジトリには含めない）
build.py            CSV → JSON → dist/index.html
dist/index.html     公開するファイル
terraform/          配信インフラ（S3 + CloudFront (OAC)）の定義
deploy.sh           index.html のアップロードとキャッシュ無効化
```

## ビルドとデプロイ

```bash
python3 build.py
AWS_PROFILE=masayosu ./deploy.sh
```

バケットや CloudFront を変えるときは `terraform/` を編集して、次のコマンドを実行します。state は S3（`msys.terraform-state-prod`）にあります。

```bash
AWS_PROFILE=masayosu terraform -chdir=terraform init   # 初回だけ
AWS_PROFILE=masayosu terraform -chdir=terraform apply
```

## データ

地図パターンは [thefifthmatt さんの Nightreign Map Patterns](https://thefifthmatt.github.io/nightreign/) のスプレッドシート（Patterns シート）を CSV で書き出したものです。CSV はリポジトリに含めていないので、ビルドするときは同じシートを書き出して `data/patterns.csv` に置いてください。場所名・一部の敵名の日本語は独自の訳です。

## 注意

FromSoftware・バンダイナムコエンターテインメントとは関係のない非公式のファンツールです。
