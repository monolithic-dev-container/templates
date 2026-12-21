#!/usr/bin/env bash
# Template "mdc" を新しいリポジトリへ展開したときと同じ形にして、3つの道を流す。
#   1. 事前ビルドの代わりに、完成品を作ってこのマシンのレジストリ（localhost:5000）に置く
#   2. 展開先の verify-mdc-image-choice.sh で、手元ビルドと事前ビルド（1 の digest）を確かめる
#   3. Linux VM の並び（pre-build.sh → ./bin/dc build → up）で起動し、code-server が動き、
#      Docker の中継と暗号化ディレクトリのマウントが使え、
#      コンテナのユーザーがホストのユーザーになっていることを確かめる
# 要るもの: docker、git、curl、Dev Container CLI（devcontainer）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TEMPLATE="${ROOT}/src/mdc"
work="$(mktemp -d "${RUNNER_TEMP:-/tmp}/mdc-template.XXXXXX")"
app="${work}/sample-app"
registry_image="localhost:5000/sample-app/mdc-features:ci"

cleanup() {
  if [ -f "${app}/.devcontainer/.env" ]; then
    (cd "${app}" && ./bin/dc down -v >/dev/null 2>&1) || true
  fi
  docker rm -f mdc-template-registry >/dev/null 2>&1 || true
  rm -rf "${work}" 2>/dev/null || true
}
trap cleanup EXIT

echo "== 展開（devcontainer-template.json を除いた中身を、新しい git リポジトリに置く）"
mkdir -p "${app}"
cp -a "${TEMPLATE}/." "${app}/"
rm -f "${app}/devcontainer-template.json"
git -C "${app}" init --quiet --initial-branch=main
git -C "${app}" add -A
git -C "${app}" -c user.name=ci -c user.email=ci@example.invalid commit --quiet -m "start from the mdc template"
cd "${app}"

echo "== 1. 完成品を作って localhost:5000 に置く（CI の事前ビルドの代わり）"
docker run -d --name mdc-template-registry -p 127.0.0.1:5000:5000 registry:2 >/dev/null
devcontainer build --workspace-folder . --config .devcontainer/image/devcontainer.json --image-name "${registry_image}"
docker push --quiet "${registry_image}"
prebuilt="$(docker image inspect --format '{{index .RepoDigests 0}}' "${registry_image}")"
echo "  事前ビルドの値: ${prebuilt}"
# 手元に残っていると pull を確かめられないので消す
docker rmi "${registry_image}" >/dev/null

echo "== 2. 手元ビルドと事前ビルドを確かめる"
./.devcontainer/host-scripts/verify-mdc-image-choice.sh "${prebuilt}"

echo "== 3. Linux VM の並び（手元ビルド）"
./bin/dc down
./.devcontainer/host-scripts/pre-build.sh
./bin/dc build
./bin/dc up -d
status=""
for _ in $(seq 1 60); do
  status="$(./bin/dc exec -T dev supervisorctl status 2>/dev/null || true)"
  if grep -Eq '^code-server +RUNNING' <<< "${status}"; then break; fi
  sleep 5
done
echo "${status}"
grep -Eq '^code-server +RUNNING' <<< "${status}" || { echo "ERROR: code-server is not RUNNING" >&2; exit 1; }
for _ in $(seq 1 30); do
  curl -fsS http://127.0.0.1:4035/healthz >/dev/null 2>&1 && break
  sleep 2
done
curl -fsS http://127.0.0.1:4035/healthz
echo
inside_user="$(./bin/dc exec -T dev id -un | tr -d '\r')"
[ "${inside_user}" = "$(whoami)" ] || { echo "ERROR: user in the container is ${inside_user}, not $(whoami)" >&2; exit 1; }
inside_uid="$(./bin/dc exec -T dev id -u | tr -d '\r')"
[ "${inside_uid}" = "$(id -u)" ] || { echo "ERROR: UID in the container is ${inside_uid}, not $(id -u)" >&2; exit 1; }
owner="$(./bin/dc exec -T dev stat -c '%u' "/home/$(whoami)/sample-app/.devcontainer/README.md" | tr -d '\r')"
[ "${owner}" = "$(id -u)" ] || { echo "ERROR: the workspace files are owned by UID ${owner} in the container" >&2; exit 1; }
echo "  OK code-server が RUNNING、/healthz が返り、コンテナのユーザーが $(whoami)（UID $(id -u)）"

# docker-socket Feature: ホストの Docker に、コンテナのユーザーが中継経由で届く
./bin/dc exec -T dev docker version --format '  OK docker server {{.Server.Version}} through the relay' \
  || { echo "ERROR: the user in the container cannot use the host's Docker (docker-socket Feature)" >&2; exit 1; }

# Docker が AppArmor を使うホストでは、コンテナが FUSE と autofs だけを足したプロファイル mdc-fuse で動いている
# （このマシンの /sys ではなく Docker に聞く。Docker が VM の中で動く Lima・Colima でも同じに判定するため）
if [[ "$(docker info --format '{{json .SecurityOptions}}')" == *apparmor* ]]; then
  label="$(./bin/dc exec -T dev cat /proc/1/attr/current | tr -d '\0')"
  [ "${label}" = "mdc-fuse (enforce)" ] || { echo "ERROR: the container runs under the AppArmor profile '${label}', not mdc-fuse" >&2; exit 1; }
  echo "  OK the container runs under the AppArmor profile mdc-fuse"
fi

# encrypted-dirs Feature: compose が渡す /dev/fuse と SYS_ADMIN、AppArmor の mdc-fuse で、利用者が暗号化ディレクトリを
# 実際にマウントして読み書きでき、外すと平文が残らない（鍵はこの試験だけの SSH 鍵）
# shellcheck disable=SC2016  # the script runs in the container, where its variables expand
./bin/dc exec -T dev bash -c '
  set -euo pipefail
  dir="${HOME}/sample-app/crypt-ci"
  rm -rf "${dir}" && mkdir -p "${dir}" ~/.ssh
  key="${HOME}/.ssh/id_ed25519"
  [ -f "${key}" ] || ssh-keygen -q -t ed25519 -N "" -f "${key}"
  cd "${dir}"
  masterkey="$(openssl rand -hex 32 | sed "s/\(..\)/\1-/g; s/-\$//")"
  mkdir notes.encrypted notes.plain
  openssl rand -hex 32 | gocryptfs -init -q -nosyslog -masterkey "${masterkey}" notes.encrypted
  echo "${masterkey}" | age -R "${key}.pub" -o notes.masterkey.age
  crypt-mount notes
  echo secret-text > notes.plain/a.txt
  crypt-umount notes
  # "! grep" would not stop the script under set -e (bash leaves a command that starts with
  # ! out of errexit), so a plain text left on the encrypted side would pass. Test it with if.
  if grep -rq secret-text notes.encrypted; then
    echo "ERROR: the plain text is on the encrypted side" >&2
    exit 1
  fi
  [ -z "$(ls -A notes.plain)" ]
  crypt-mount notes >/dev/null
  [ "$(cat notes.plain/a.txt)" = secret-text ]
  crypt-umount notes >/dev/null
  echo "  OK crypt-mount and crypt-umount work, and nothing plain is left on disk"
' || { echo "ERROR: the encrypted directory could not be mounted (encrypted-dirs Feature)" >&2; exit 1; }

# encrypted-dirs Feature, through autofs: the map lists every <name>.encrypted of the
# repository, and opening <name>.plain mounts it. automount mounts an autofs trigger at each
# .plain, and the helper mounts gocryptfs on it, so both mounts have to pass AppArmor.
# The map is made again here (as root, the way the container's start makes it), and
# automount is told to read it.
if ./bin/dc exec -T dev grep -q autofs /proc/filesystems; then
  # with-contenv (the script's interpreter) needs /command on PATH, which docker exec does not
  # have; the container's environment is already there, so run the script with bash
  ./bin/dc exec -T -u root dev bash -c 'bash /etc/s6-overlay/scripts/autofs-setup.sh && { pkill -HUP -x automount || true; } && sleep 2'
  # shellcheck disable=SC2016  # the script runs in the container, where its variables expand
  if ./bin/dc exec -T dev bash -c '
    set -euo pipefail
    plain="${HOME}/sample-app/crypt-ci/notes.plain"
    [ "$(cat "${plain}/a.txt")" = secret-text ]
    grep -q " ${plain} .* - fuse\.gocryptfs " /proc/self/mountinfo
  '; then
    echo "  OK opening a .plain mounts it through autofs"
  else
    echo "ERROR: opening the .plain did not mount it through autofs" >&2
    ./bin/dc exec -T -u root dev sh -c 'pgrep -a automount; grep -e autofs -e gocryptfs /proc/self/mountinfo; tail -n 20 /etc/auto.crypt-direct' >&2 || true
    if sudo -n true 2>/dev/null; then
      sudo dmesg | grep 'apparmor="DENIED"' | tail -n 5 >&2 || true
    fi
    exit 1
  fi
else
  echo "  NOTE the kernel of this host has no autofs; the mount through autofs is not tried"
fi
# Clean up. While the map lists notes.plain, automount keeps its trigger mounted there, and
# rm -rf stops at it ("Device or resource busy"). Unmount, remove the encrypted directory,
# make the map again and tell automount, which then removes the trigger.
# shellcheck disable=SC2016  # the scripts run in the container, where their variables expand
./bin/dc exec -T dev bash -c 'cd "${HOME}/sample-app/crypt-ci" && { crypt-umount notes >/dev/null 2>&1 || true; } && rm -rf notes.encrypted notes.masterkey.age'
if ./bin/dc exec -T dev grep -q autofs /proc/filesystems; then
  ./bin/dc exec -T -u root dev bash -c 'bash /etc/s6-overlay/scripts/autofs-setup.sh >/dev/null && { pkill -HUP -x automount || true; } && sleep 2'
fi
# shellcheck disable=SC2016  # the script runs in the container, where its variables expand
./bin/dc exec -T dev bash -c 'rm -rf "${HOME}/sample-app/crypt-ci"'

./bin/dc down -v

# (after the container is down, so that unloading the profile touches no running container)
# check-apparmor-profile.sh tells the causes apart, and stops on each of them
if [[ "$(docker info --format '{{json .SecurityOptions}}')" == *apparmor* ]]; then
  out="$(DOCKER_HOST=unix:///nonexistent.sock ./.devcontainer/host-scripts/check-apparmor-profile.sh 2>&1)" && rc=0 || rc=$?
  { [ "${rc}" != 0 ] && grep -q 'docker info が失敗しました' <<< "${out}"; } || { echo "ERROR: the check did not stop on a Docker it cannot reach: ${out}" >&2; exit 1; }
  cp .devcontainer/.env "${work}/env.saved"
  sed -i 's#^MDC_IMAGE=.*#MDC_IMAGE="localhost:5000/no-such/image@sha256:0000000000000000000000000000000000000000000000000000000000000000"#' .devcontainer/.env
  out="$(./.devcontainer/host-scripts/check-apparmor-profile.sh 2>&1)" && rc=0 || rc=$?
  cp "${work}/env.saved" .devcontainer/.env
  { [ "${rc}" != 0 ] && grep -q 'がこのマシンの Docker にありません' <<< "${out}"; } || { echo "ERROR: the check did not name a missing image: ${out}" >&2; exit 1; }
  if sudo -n true 2>/dev/null; then
    sudo apparmor_parser -R /etc/apparmor.d/mdc-fuse
    out="$(./.devcontainer/host-scripts/check-apparmor-profile.sh 2>&1)" && rc=0 || rc=$?
    sudo apparmor_parser -r -W /etc/apparmor.d/mdc-fuse
    { [ "${rc}" != 0 ] && grep -q 'このホストに読み込まれていません' <<< "${out}"; } || { echo "ERROR: the check did not say the profile is not loaded: ${out}" >&2; exit 1; }
  fi
  echo "  OK check-apparmor-profile.sh stops and names the cause: no Docker, no image, profile not loaded"
fi
echo "== 合格"
