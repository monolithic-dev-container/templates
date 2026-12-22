#!/usr/bin/env bash
# compose が使う AppArmor のプロファイル mdc-fuse で、コンテナを起動できるかを確かめる。
# pre-build.sh から、prepare-mdc-image.sh の後に呼ぶ（.devcontainer/.env の MDC_IMAGE を使う）。
# sudo は使わない（VS Code の initializeCommand では入力できないため）。読み込まれているかは
# root でないと読めないので、そのプロファイルを指定して完成品で /bin/true を動かして確かめる。
#   Docker が AppArmor を使っていない（macOS の Docker Desktop など） → 何もせず 0
#   起動できる                                                         → 0
#   それ以外                                                           → 理由を分けて出して 1
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" &>/dev/null && pwd)
REPOSITORY_ROOT=$(cd "${SCRIPT_DIR}/../.." &>/dev/null && pwd)
ENV_FILE="${REPOSITORY_ROOT}/.devcontainer/.env"
PROFILE_NAME="mdc-fuse"

# docker info --format は、デーモンに届かなくても 0 で終わり、空を出すことがある（その空を
# 「AppArmor を使っていない」と読むと、何も言わずに通ってしまう）。先にデーモンに届くかを
# docker version で確かめる。こちらはサーバーに届かなければ 0 以外で終わる。
if ! server="$(docker version --format '{{.Server.Version}}' 2>&1)" || [ -z "${server}" ]; then
  echo "ERROR: docker version が失敗しました。Docker のデーモンに届きません。Docker が動いているかを確かめてください:" >&2
  echo "${server}" >&2
  exit 1
fi
security="$(docker info --format '{{json .SecurityOptions}}')"
case "${security}" in
  *apparmor*) ;;
  *) exit 0 ;;
esac

if [ ! -f "${ENV_FILE}" ]; then
  echo "ERROR: ${ENV_FILE} がありません（pre-build.sh から、generate-env.sh と prepare-mdc-image.sh の後に流します）" >&2
  exit 1
fi
# MDC_IMAGE=値 / "値" / '値'。前後の空白と、引用符の外の行末のコメントは読み飛ばす
image="$(sed -n \
  -e "s/^[[:space:]]*MDC_IMAGE[[:space:]]*=[[:space:]]*\"\([^\"]*\)\".*$/\1/p" \
  -e "s/^[[:space:]]*MDC_IMAGE[[:space:]]*=[[:space:]]*'\([^']*\)'.*$/\1/p" \
  -e "s/^[[:space:]]*MDC_IMAGE[[:space:]]*=[[:space:]]*\([^\"'[:space:]#][^[:space:]#]*\).*$/\1/p" \
  "${ENV_FILE}" | tail -n 1)"
if [ -z "${image}" ]; then
  echo "ERROR: ${ENV_FILE} に MDC_IMAGE がありません（prepare-mdc-image.sh が書きます）" >&2
  exit 1
fi
if ! docker image inspect "${image}" >/dev/null 2>&1; then
  echo "ERROR: 完成品 ${image} がこのマシンの Docker にありません（prepare-mdc-image.sh が用意します）" >&2
  exit 1
fi

if out="$(docker run --rm --entrypoint /bin/true --security-opt "apparmor=${PROFILE_NAME}" "${image}" 2>&1)"; then
  echo "OK AppArmor のプロファイル ${PROFILE_NAME} でコンテナを起動できる"
  exit 0
fi
echo "${out}" >&2
case "$(printf '%s' "${out}" | tr '[:upper:]' '[:lower:]')" in
  *apparmor*)
    echo "ERROR: AppArmor のプロファイル ${PROFILE_NAME} でコンテナを起動できません。このホストに読み込まれていません。" >&2
    echo "       コンテナは compose の security_opt でこれを使います。次を1回流してください（sudo を使います）:" >&2
    echo "       ./.devcontainer/host-scripts/load-apparmor-profile.sh" >&2
    ;;
  *)
    echo "ERROR: ${PROFILE_NAME} を確かめるためのコンテナを起動できませんでした（上の Docker の出力を見てください）。" >&2
    ;;
esac
exit 1
