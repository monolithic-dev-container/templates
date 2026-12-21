#!/usr/bin/env bash
# AppArmor のプロファイル mdc-fuse（apparmor/mdc-fuse）をこのホストに読み込む。
# Linux のホストで、AppArmor が有効なとき（Ubuntu など）に1回流す。sudo を使う。
#   ./.devcontainer/host-scripts/load-apparmor-profile.sh
# プロファイルのファイルが変わったら、もう一度流す（-r で入れ替える）。ホストを再起動したときも
# -W でキャッシュに書いてあるので読み直されるが、消えていたらもう一度流す。
#
# コンテナは compose の security_opt で apparmor=mdc-fuse を使う。Docker の既定のプロファイルは
# マウントを全部拒むので、暗号化ディレクトリ（encrypted-dirs Feature の gocryptfs）の FUSE の
# マウントが通らない。mdc-fuse は既定のプロファイルに FUSE のマウントだけを足したもの。
# AppArmor が無いホスト（macOS の Docker Desktop、SELinux の Linux など）では Docker がこの指定を
# 使わないので、何もしなくてよい。
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" &>/dev/null && pwd)
PROFILE_FILE="${SCRIPT_DIR}/apparmor/mdc-fuse"
PROFILE_NAME="mdc-fuse"

if [ "$(uname -s)" != Linux ] || [ "$(cat /sys/module/apparmor/parameters/enabled 2>/dev/null || true)" != Y ]; then
  echo "AppArmor はこのホストで有効ではありません。読み込むものはありません。"
  exit 0
fi
if ! command -v apparmor_parser >/dev/null 2>&1 && ! sudo sh -c 'command -v apparmor_parser' >/dev/null 2>&1; then
  echo "ERROR: apparmor_parser がありません（Ubuntu なら apparmor パッケージ）" >&2
  exit 1
fi

sudo apparmor_parser -r -W "${PROFILE_FILE}"

loaded="$(sudo cat /sys/kernel/security/apparmor/profiles)"
if grep -qx "${PROFILE_NAME} (enforce)" <<< "${loaded}"; then
  echo "OK ${PROFILE_NAME} を読み込みました（enforce）"
else
  echo "ERROR: ${PROFILE_NAME} が読み込まれていません" >&2
  exit 1
fi
