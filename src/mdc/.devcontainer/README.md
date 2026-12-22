# Monolithic Dev Container（MDC）

このリポジトリの開発コンテナです。Docker Compose で動かし、イメージは2層で作ります。

- **1層目（完成品）**：公開ベース `ghcr.io/monolithic-dev-container/base` ＋ `image/devcontainer.json` に書いた Feature（いまは code-server）。各マシンで作るか、CI が作ったものを pull するかを選べます（`image/README.md`）。既定は各マシンで作る手元ビルドです。
- **2層目（`Dockerfile`）**：1層目を `FROM ${MDC_IMAGE}` で使い、コンテナのユーザーをホストのユーザー（名前・UID・GID）に付け替えます。bind mount したファイルの持ち主を合わせるためです。

## 起動する

### Mac などの VS Code

Dev Containers 拡張で「Reopen in Container」を選びます。`initializeCommand` の `host-scripts/pre-build.sh` が `.env` を作り、マウント元を用意し、完成品を用意してから、2層目をビルドして起動します。

要るもの：Docker（Docker Desktop など）、手元ビルドでは Dev Container CLI（`devcontainer`）か `npx`。

### Docker が AppArmor を使うホスト（初めに1回）

Ubuntu など、Docker が AppArmor を使うホストでは、初めに1回プロファイル `mdc-fuse` を読み込みます（sudo を使います）。`/etc/apparmor.d/mdc-fuse` に置いてから読み込むので、再起動の後も読み込まれます。プロファイルのファイルが変わったときも流し直します。

```bash
./.devcontainer/host-scripts/load-apparmor-profile.sh
```

`pre-build.sh` は、このプロファイルでコンテナを起動できなければ、理由とこのコマンドを出して止まります。Docker が AppArmor を使わないホスト（macOS の Docker Desktop など）では Docker がこの指定を使わないので、何もしなくて構いません。Docker が Lima・Colima の VM の中で動き、その VM で AppArmor が有効なときは、スクリプトが VM の中で読み込む手順を出して止まります。手順は次のとおりです（`<VM の名前>` は Lima の VM の名前で、`limactl list` で見られます。Colima では `limactl shell <VM の名前>` の代わりに `colima ssh --` を使います）。

```bash
limactl shell <VM の名前> sudo install -m 644 "$PWD/.devcontainer/host-scripts/apparmor/mdc-fuse" /etc/apparmor.d/mdc-fuse
limactl shell <VM の名前> sudo apparmor_parser -r -W /etc/apparmor.d/mdc-fuse
```

VM からこのリポジトリのファイルが見えないとき（Lima が既定でマウントするのはホームディレクトリの下です）は、プロファイルの中身を VM の `/etc/apparmor.d/mdc-fuse` に写してから2行目を流します。

#### なぜ既定のプロファイルを使わないか

暗号化ディレクトリ（encrypted-dirs Feature）は、`.plain` を開くと automount が autofs の入口をマウントし、そこに gocryptfs が FUSE でマウントします。Docker の既定のプロファイル `docker-default` はマウントを全部拒むので、`/dev/fuse` と `SYS_ADMIN` があっても、どちらのマウントも通りません。

| 選び方 | マウント | ほかの制限 |
| --- | --- | --- |
| `docker-default`（Docker の既定） | 全部拒む（暗号化ディレクトリが使えない） | Docker の既定のまま |
| `apparmor=unconfined` | 全部通る | AppArmor の制限が全部外れる |
| `mdc-fuse`（このリポジトリ） | `/home` の下への `fuse`・`fuse.*`・`autofs` と、automount が起動のときに試す `/tmp/auto*` への `autofs` だけ通る | `docker-default` と同じ |

`mdc-fuse` は `docker-default`（moby の `profiles/apparmor/template.go`）の写しで、`deny mount` を上のマウントの許可に替えただけです。残る境界は次のとおりです。

- コンテナの中の root は、`/home` の下の任意のパスに FUSE か autofs をマウントできます（`SYS_ADMIN` を持つため）。
- 写しなので、Docker が `docker-default` を変えても、こちらは自動では追いつきません。

### Linux VM（VS Code を使わない）

リポジトリのルートで流します。`bin/dc` は `docker compose` のラッパーで、`devcontainer.json` と同じ2つの compose ファイルを使います。

```bash
./bin/dc down && ./.devcontainer/host-scripts/pre-build.sh && ./bin/dc build && ./bin/dc up -d
./bin/dc exec dev bash
```

`docker compose build` は `devcontainer.json` を読みませんが、Feature は1層目に入っているので2層目のビルドには要りません。

### k8s の Pod

事前ビルドの完成品をそのまま使います（Pod は手元ビルドしません）。合わせるホストのユーザーも bind mount も無いので、2層目の付け替えは使わず、コンテナは root で起動し（s6-overlay と sshd が root を要る）、作業はベースの固定ユーザー mdc（UID・GID 10000）が行います。PVC の持ち主は `fsGroup` で合わせます。マウントとポートは Pod のマニフェストに書きます。

## 各自が変える値

| 値 | 置き場所 |
| --- | --- |
| 使う Feature と options | `image/devcontainer.json` |
| ホストからのマウント | `docker-compose.mounts.yml` と `host-scripts/prepare-mounts.sh` |
| 公開するポート | `docker-compose.yml` の `ports` と `host-scripts/generate-env.sh` |
| このリポジトリだけのサービス | `../workloads/supervisord/conf.d/*.conf` |
| 2層目に足すパッケージ | `Dockerfile` |
| 事前ビルドするか | Actions の変数 `MDC_PREBUILD`（`image/README.md`） |

このマシンだけの値（git 管理外、1行ずつ）：

- `.devcontainer/mdc-image`：使う完成品（`image/README.md`）
- `.devcontainer/mdc-port-offset`：ホスト側のポートをずらす数（同じマシンで clone を2つ動かすとき）
- `.devcontainer/mdc-compose-project-name`：compose のプロジェクト名（既定はフォルダ名から作る）

## 確かめる

`host-scripts/verify-mdc-image-choice.sh` が、手元ビルドと事前ビルドの両方で起動して code-server が動くことを確かめます（`image/README.md`）。

---

このディレクトリは Dev Container Template `ghcr.io/monolithic-dev-container/templates/mdc` から始めました。Template は展開した時点の写しで、元の Template の直しは自動では届きません。ベースは `image/devcontainer.json` の digest、Feature は版で届きます。
