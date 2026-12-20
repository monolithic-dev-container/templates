#!/usr/bin/env bash
# .devcontainer/.env を作る。docker compose がこのファイルから値を読む（pre-build.sh から呼ばれる）。
#   - ホストのユーザー（2層目の付け替えに使う）
#   - compose のプロジェクト名と公開ポート（同じマシンで clone を2つ同時に動かせるように、clone ごとに変える）
#   - ホストの Docker の API の版
# 完成品の MDC_IMAGE は、この後に prepare-mdc-image.sh が足す。
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" &>/dev/null && pwd)
REPOSITORY_ROOT=$(cd "${SCRIPT_DIR}/../.." &>/dev/null && pwd)
cd "${REPOSITORY_ROOT}"

# コンテナの中でのこの clone の置き場所（/home/<ユーザー>/<フォルダ名>）。
# devcontainer.json の workspaceFolder（${localWorkspaceFolderBasename}）と同じ値になる
MDC_REPO_ROOT=$(basename "${REPOSITORY_ROOT}")

# compose のプロジェクト名（コンテナ・volume の名前の頭）。既定はフォルダ名から作る。
# 環境変数 MDC_COMPOSE_PROJECT_NAME か .devcontainer/mdc-compose-project-name（git 管理外、1行）で上書きできる。
MDC_COMPOSE_PROJECT_NAME="${MDC_COMPOSE_PROJECT_NAME:-}"
if [ -z "${MDC_COMPOSE_PROJECT_NAME}" ] && [ -f .devcontainer/mdc-compose-project-name ]; then
  MDC_COMPOSE_PROJECT_NAME="$(tr -d '[:space:]' < .devcontainer/mdc-compose-project-name)"
fi
if [ -z "${MDC_COMPOSE_PROJECT_NAME}" ]; then
  MDC_COMPOSE_PROJECT_NAME="$(printf '%s' "${MDC_REPO_ROOT}" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9_-]/-/g' -e 's/^[^a-z0-9]*//')--mdc"
fi

# ホスト側の公開ポートのオフセット。環境変数 MDC_PORT_OFFSET か .devcontainer/mdc-port-offset
# （git 管理外、数字1つ）。既定は 0。
MDC_PORT_OFFSET="${MDC_PORT_OFFSET:-}"
if [ -z "${MDC_PORT_OFFSET}" ] && [ -f .devcontainer/mdc-port-offset ]; then
  MDC_PORT_OFFSET="$(tr -d '[:space:]' < .devcontainer/mdc-port-offset)"
fi
MDC_PORT_OFFSET="${MDC_PORT_OFFSET:-0}"
case "${MDC_PORT_OFFSET}" in
  ''|*[!0-9]*) echo "ERROR: MDC_PORT_OFFSET must be a non-negative number (got: ${MDC_PORT_OFFSET})" >&2; exit 1 ;;
esac

# ホストの Docker daemon の API の版（コンテナの中の docker CLI に渡す）。読めなければ 1.43
DOCKER_API_VERSION="$(docker version --format '{{.Server.APIVersion}}' 2>/dev/null || true)"
DOCKER_API_VERSION="${DOCKER_API_VERSION:-1.43}"

cat > .devcontainer/.env << EOF2
UID="$(id -u)"
GID="$(id -g)"
UNAME="$(whoami)"
GNAME="$(id -n -g | sed 's/ /\\u00A0/g')"
MDC_REPO_ROOT="${MDC_REPO_ROOT}"
MDC_COMPOSE_PROJECT_NAME="${MDC_COMPOSE_PROJECT_NAME}"
MDC_PORT_CODE_SERVER="$((4035 + MDC_PORT_OFFSET))"
DOCKER_API_VERSION="${DOCKER_API_VERSION}"
EOF2

echo "Wrote .devcontainer/.env:"
cat .devcontainer/.env
