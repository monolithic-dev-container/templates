#!/usr/bin/env bash
# compose が使う AppArmor のプロファイル mdc-fuse が、このホストに読み込まれているかを確かめる。
# pre-build.sh から呼ぶ。sudo は使わない（VS Code の initializeCommand では入力できないため）。
#   読み込まれている、または AppArmor が無いホスト   → 何も言わずに 0
#   AppArmor が有効で、読み込まれていない           → 読み込むコマンドを出して 1
#   root でないと確かめられないホスト               → そう言って 0（Docker が起動のときに止める）
set -euo pipefail

PROFILE_NAME="mdc-fuse"
profiles=/sys/kernel/security/apparmor/profiles

if [ "$(uname -s)" != Linux ] || [ "$(cat /sys/module/apparmor/parameters/enabled 2>/dev/null || true)" != Y ]; then
  exit 0
fi
if [ ! -r "${profiles}" ]; then
  echo "注意: AppArmor のプロファイル ${PROFILE_NAME} が読み込まれているかを、root でないので確かめられません。" >&2
  echo "      読み込まれていないと、コンテナの起動で Docker が止まります。そのときは次を流してください:" >&2
  echo "      ./.devcontainer/host-scripts/load-apparmor-profile.sh" >&2
  exit 0
fi
if grep -qx "${PROFILE_NAME} (enforce)" "${profiles}"; then
  exit 0
fi
echo "ERROR: AppArmor のプロファイル ${PROFILE_NAME} がこのホストに読み込まれていません。" >&2
echo "       コンテナは compose の security_opt でこれを使います。次を1回流してください（sudo を使います）:" >&2
echo "       ./.devcontainer/host-scripts/load-apparmor-profile.sh" >&2
exit 1
