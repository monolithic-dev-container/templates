# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 2層目: ホストのユーザーへの付け替え
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 1層目（完成品）= 公開ベース ghcr.io/monolithic-dev-container/base + Feature。
#   定義は ./image/devcontainer.json（devcontainer build だけが読む）。
#   どの完成品を使うかは MDC_IMAGE で選ぶ。値は host-scripts/prepare-mdc-image.sh が
#   .devcontainer/.env に書き、docker-compose.yml の build args で渡る。
#     mdc-features:local                このマシンで devcontainer build したもの（手元ビルド）
#     <GHCR の名前>@sha256:<digest>     CI（.github/workflows/mdc-image.yml）が作ったもの（事前ビルド）
# ベースはホストに依存しないダミーユーザー mdc（UID/GID 10000）で作られている。
# bind mount したファイルの持ち主を合わせるため、ここで mdc をホストのユーザーへ付け替える。
# このリポジトリだけで要るもの（追加のパッケージなど）は、付け替えの前（USER mdc の間）に足す。
# 対応 platform: linux/amd64, linux/arm64
ARG MDC_IMAGE=mdc-features:local
# 完成品の名前と digest は MDC_IMAGE で渡す（タグは書かない）
# hadolint ignore=DL3006
FROM ${MDC_IMAGE}

ARG GID
ARG GNAME
ARG UID
ARG UNAME
ARG MDC_REPO_ROOT
ARG MDC_COMPOSE_PROJECT_NAME

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# 1. ホスト由来のグループを確保する（GID の衝突はベースの setup-group.sh が空き GID へ退避して解く）
# 2. UNAME≠mdc ならユーザー名とホームを付け替え、/home/mdc を指す絶対パスの symlink と
#    uv tools の shebang などを新しいホームへ書き換える
# 3. UID・主グループ・補助グループ（supervisor, docker）を合わせ、ダミーのグループを消す
# 4. sudoers、MDC_REPO_ROOT のディレクトリ、env.sh への追記、所有権を合わせる
# docker.sock の GID はここでは扱わない。ホストのソケットは /var/run/docker-host.sock に
# マウントし、ベースの docker-sock-proxy が /var/run/docker.sock を root:docker で中継する。
# hadolint ignore=DL3002,DL3066
USER root
RUN /usr/local/bin/setup-group.sh "${GNAME}" "${GID}" && \
    if [ "${UNAME}" != "mdc" ]; then \
      usermod -l "${UNAME}" -d "/home/${UNAME}" mdc && \
      mv /home/mdc "/home/${UNAME}" && \
      find "/home/${UNAME}" -type l | while IFS= read -r link; do \
        target="$(readlink "${link}")"; \
        case "${target}" in \
          /home/mdc/*) ln -sfn "/home/${UNAME}/${target#/home/mdc/}" "${link}" ;; \
        esac; \
      done && \
      if [ -d "/home/${UNAME}/.local/share/uv/tools" ]; then \
        grep -rlI "/home/mdc/" "/home/${UNAME}/.local/share/uv/tools" 2>/dev/null \
          | xargs -r sed -i "s|/home/mdc/|/home/${UNAME}/|g"; \
      fi; \
    fi && \
    usermod -o -u "${UID}" -g "${GNAME}" -G supervisor,docker "${UNAME}" && \
    if [ "${GNAME}" != "mdc" ] && getent group mdc >/dev/null 2>&1; then \
      groupdel mdc || true; \
    fi && \
    if getent group mdc-orig >/dev/null 2>&1; then \
      groupdel mdc-orig || true; \
    fi && \
    echo "${UNAME} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/mdc-user && \
    chmod 0440 /etc/sudoers.d/mdc-user && \
    mkdir -p "/home/${UNAME}/${MDC_REPO_ROOT}" && \
    echo "export MDC_COMPOSE_PROJECT_NAME=${MDC_COMPOSE_PROJECT_NAME}" >> "/home/${UNAME}/env.sh" && \
    echo "export MDC_COMPOSE_PROJECT_NAME=${MDC_COMPOSE_PROJECT_NAME}" >> /root/env.sh && \
    chown -R "${UID}:${GID}" "/home/${UNAME}" /var/lib/redis /data /usr/src/app

# ベースの /home/mdc を指す値を、付け替えたユーザーで上書きする
# provision-mise-runtime.sh（mise のツールの入れ直し）が compose のプロジェクト名を読む
ENV MDC_COMPOSE_PROJECT_NAME=${MDC_COMPOSE_PROJECT_NAME}
ENV JAVA_HOME="/home/${UNAME}/.sdkman/candidates/java/current"
ENV PATH="/home/${UNAME}/.sdkman/candidates/java/current/bin:/home/${UNAME}/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

WORKDIR /home/${UNAME}/${MDC_REPO_ROOT}

# ENTRYPOINT ["/init"]（s6-overlay）はベースから引き継ぐ。/init は root で起動する必要があるため、
# 最後の USER は root のままにする（DL3002）。公開ポートは docker-compose.yml の ports が正本。
