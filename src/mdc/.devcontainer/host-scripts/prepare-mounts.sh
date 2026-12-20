#!/usr/bin/env bash
# docker-compose.mounts.yml が bind mount するホスト側のファイルとディレクトリを用意する
# （無いと docker compose が起動を断る）。pre-build.sh から呼ばれる。
# マウントを足すときは、docker-compose.mounts.yml とこのファイルの両方に足す。
set -euo pipefail

for dir in \
  "${HOME}/.ssh" \
  "${HOME}/.secrets" \
  "${HOME}/.config/code-server" \
  "${HOME}/.local/share/code-server"; do
  mkdir -p "${dir}"
done

[ -e "${HOME}/.gitconfig" ] || touch "${HOME}/.gitconfig"

# ~/.secrets は秘密の置き場所なので、本人以外から読めないようにする
chmod 700 "${HOME}/.secrets"
