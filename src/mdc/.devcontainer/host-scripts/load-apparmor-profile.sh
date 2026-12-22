#!/usr/bin/env bash
# AppArmor のプロファイル mdc-fuse（apparmor/mdc-fuse）を、Docker が動くホストに読み込む。
# Docker が AppArmor を使うホスト（Ubuntu など）で1回流す。sudo を使う。
#   ./.devcontainer/host-scripts/load-apparmor-profile.sh
# プロファイルのファイルが変わったら、もう一度流す。
#
# /etc/apparmor.d/mdc-fuse に置いてから読み込む。起動のときに AppArmor が読むのは /etc/apparmor.d
# の中だけなので、そこに置かないと再起動で消える。リポジトリの中のファイル（利用者が書ける）を
# root で直接読み込むことも避けられる。
#
# コンテナは compose の security_opt で apparmor=mdc-fuse を使う。Docker の既定のプロファイルは
# マウントを全部拒むので、暗号化ディレクトリ（encrypted-dirs Feature）の gocryptfs と autofs の
# マウントが通らない。mdc-fuse は既定のプロファイルに、/home の下への FUSE と autofs のマウント
# だけを足したもの（../README.md の「AppArmor」）。
#
# どのホストで読み込むかは、Docker に聞いて決める（docker info）。AppArmor を使わない Docker
# （macOS の Docker Desktop、SELinux の Linux など）では、Docker がこの指定を使わないので何もしない。
# Docker が別のマシン（Lima・Colima の VM など）で動いていて、そこが AppArmor を使うときは、
# そのマシンの中で流す手順を出して止まる。
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" &>/dev/null && pwd)
PROFILE_FILE="${SCRIPT_DIR}/apparmor/mdc-fuse"
PROFILE_NAME="mdc-fuse"
INSTALLED="/etc/apparmor.d/${PROFILE_NAME}"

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
  *)
    echo "Docker は AppArmor を使っていません。読み込むものはありません。"
    exit 0
    ;;
esac

# Docker のデーモンがこのマシンで動いているか（Lima・Colima では VM の中で動く）
docker_name="$(docker info --format '{{.Name}}')"
this_name="$(uname -n)"
if [ "$(uname -s)" != Linux ] || [ "${docker_name}" != "${this_name}" ]; then
  echo "ERROR: Docker は別のマシン（${docker_name}）で動いていて、そこで AppArmor が有効です。" >&2
  echo "       そのマシンの中で、このプロファイルを読み込んでください。Lima なら次のとおりです（Colima は colima ssh）:" >&2
  echo "       limactl shell <VM の名前> sudo install -m 644 '${PROFILE_FILE}' ${INSTALLED}" >&2
  echo "       limactl shell <VM の名前> sudo apparmor_parser -r -W ${INSTALLED}" >&2
  echo "       （VM から Mac のこのファイルが見えないときは、中身を VM の ${INSTALLED} に写してから流します）" >&2
  exit 1
fi

if ! sudo sh -c 'command -v apparmor_parser' >/dev/null 2>&1; then
  echo "ERROR: apparmor_parser がありません（Ubuntu なら apparmor パッケージ）" >&2
  exit 1
fi

sudo install -m 644 "${PROFILE_FILE}" "${INSTALLED}"
sudo apparmor_parser -r -W "${INSTALLED}"

loaded="$(sudo cat /sys/kernel/security/apparmor/profiles)"
if grep -qx "${PROFILE_NAME} (enforce)" <<< "${loaded}"; then
  echo "OK ${PROFILE_NAME} を ${INSTALLED} に置いて読み込みました（enforce、再起動の後も読み込まれます）"
else
  echo "ERROR: ${PROFILE_NAME} が読み込まれていません" >&2
  exit 1
fi
