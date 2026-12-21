#!/usr/bin/env bash
# コンテナをビルド・起動する前に、ホストで流す。
#   VS Code: devcontainer.json の initializeCommand
#   Linux VM: ./bin/dc build の前に手で流す（../../README.md の「Linux VM」）
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" &>/dev/null && pwd)
REPOSITORY_ROOT=$(cd "${SCRIPT_DIR}/../.." &>/dev/null && pwd)
cd "${REPOSITORY_ROOT}"

./.devcontainer/host-scripts/check-apparmor-profile.sh
./.devcontainer/host-scripts/generate-env.sh
./.devcontainer/host-scripts/prepare-mounts.sh
./.devcontainer/host-scripts/prepare-mdc-image.sh
