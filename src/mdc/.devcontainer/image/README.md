# 完成品イメージ（1層目）

このディレクトリの `devcontainer.json` が、完成品イメージ＝「公開ベース `ghcr.io/monolithic-dev-container/base` ＋ このリポジトリで使う Feature」の定義です。Feature を入れられるのは `devcontainer build` だけなので、完成品はこのファイルから `devcontainer build` で作り、2層目（`../Dockerfile`）が `FROM ${MDC_IMAGE}` で使います。2層目から先（ユーザーの付け替え、`docker compose build` → `up`）は、どちらの完成品でも同じです。

## 組み立てる場所：手元ビルドと事前ビルド

| | 手元ビルド | 事前ビルド |
| --- | --- | --- |
| 誰が作るか | 各マシンが `devcontainer build` する | CI（`.github/workflows/mdc-image.yml`）が作って、このリポジトリの GHCR に置く |
| 各マシンですること | ビルドする（Dev Container CLI か npx が要る） | `docker pull` するだけ |
| `MDC_IMAGE` の値 | `mdc-features:local`（既定値） | CI の実行結果に出る `ghcr.io/<owner>/<repo>/mdc-features@sha256:<digest>` |
| 使える経路 | Mac の VS Code、Linux VM | Mac の VS Code、Linux VM、k8s の Pod（Pod は完成品をそのまま使う） |

既定は手元ビルドです。CI の設定が無くても、clone してすぐに始められます。

### リポジトリ（または org）で選ぶ：事前ビルドするか

Actions の変数 `MDC_PREBUILD` で選びます。

- `true`：`main` で `.devcontainer/image/` が変わったとき（と手動実行のとき）に、CI が amd64・arm64 の完成品を作って置きます。実行結果の Summary に、各マシンで使う `MDC_IMAGE` の値（Index Digest 付きの名前）が出ます。
- 未設定（`true` 以外）：CI は何もしません。各マシンが手元ビルドします。

パッケージはリポジトリと同じ公開範囲で作られます。非公開のリポジトリでは、pull するマシンで先に `docker login ghcr.io` が要ります（`read:packages` を持つトークンで）。

### マシンで選ぶ：どちらの完成品を使うか

`../host-scripts/prepare-mdc-image.sh`（`pre-build.sh` から呼ばれる）が、次の強い順に `MDC_IMAGE` を決めて `../.env` に書きます。

1. 環境変数 `MDC_IMAGE`
2. `.devcontainer/mdc-image`（このマシンだけの設定。git 管理外。値を1行書く）
3. 既定値 `mdc-features:local`

`mdc-features:local` なら手元ビルドし、それ以外は digest 付きの名前だけを受け付けて `docker pull` します。

## 両方の道をこのマシンで確かめる

`../host-scripts/verify-mdc-image-choice.sh` が、手元ビルドと事前ビルドを1回ずつ流して確かめます。いま使っている clone とコンテナには触りません（コミット済みの中身を一時フォルダへ clone し、別の compose プロジェクト名 `mdc-verify--mdc` と別のポート（code-server は 4335）で起動し、終わったら止めて消します）。

```bash
./.devcontainer/host-scripts/verify-mdc-image-choice.sh
```

引数を省くと、GHCR の `mdc-features:latest` の digest を調べて事前ビルドの値に使います（事前ビルドしていないリポジトリでは、digest 付きの名前を引数に渡します）。

## Feature を増やす・版を上げる

`devcontainer.json` の `features` を書き換えます。`devcontainer-lock.json` は、手元で `devcontainer build --workspace-folder . --config .devcontainer/image/devcontainer.json --image-name mdc-features:local` を流すと作られ、Feature を digest で固定します。作られたらコミットします。
