#!/usr/bin/env bash
# compose が使う AppArmor のプロファイル mdc-fuse で、コンテナを起動できるかを確かめる。
# pre-build.sh から、prepare-mdc-image.sh の後に呼ぶ（.devcontainer/.env の MDC_IMAGE を使う）。
# sudo は使わない（VS Code の initializeCommand では入力できないため）。読み込まれているかは
# root でないと読めないので、そのプロファイルを指定して完成品で /bin/true を動かして確かめる。
#   Docker のホストで AppArmor が有効でない（macOS の Docker Desktop など） → 何もせず 0
#   起動できる                                                              → 0
#   起動できない（読み込まれていない）                                        → 読み込むコマンドを出して 1
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" &>/dev/null && pwd)
REPOSITORY_ROOT=$(cd "${SCRIPT_DIR}/../.." &>/dev/null && pwd)
PROFILE_NAME="mdc-fuse"

case "$(docker info --format '{{json .SecurityOptions}}')" in
  *apparmor*) ;;
  *) exit 0 ;;
esac

image="$(sed -n 's/^MDC_IMAGE="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' "${REPOSITORY_ROOT}/.devcontainer/.env" | tail -n 1)"
if [ -z "${image}" ]; then
  echo "ERROR: .devcontainer/.env に MDC_IMAGE がありません（prepare-mdc-image.sh の後に流してください）" >&2
  exit 1
fi

if out="$(docker run --rm --entrypoint /bin/true --security-opt "apparmor=${PROFILE_NAME}" "${image}" 2>&1)"; then
  echo "OK AppArmor のプロファイル ${PROFILE_NAME} でコンテナを起動できる"
  exit 0
fi
echo "${out}" >&2
echo "ERROR: AppArmor のプロファイル ${PROFILE_NAME} でコンテナを起動できません（このホストに読み込まれていないと、こうなります）。" >&2
echo "       コンテナは compose の security_opt でこれを使います。次を1回流してください（sudo を使います）:" >&2
echo "       ./.devcontainer/host-scripts/load-apparmor-profile.sh" >&2
exit 1
