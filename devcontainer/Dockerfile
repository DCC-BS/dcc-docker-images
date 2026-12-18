# Shared dev container base for DCC-BS repos: Ubuntu 24.04 + mise + zsh.
# Per-project tools (bun, node, varlock, usage, pass-cli) are NOT baked in —
# each repo installs them at container create time with `mise install` (its
# .devcontainer/scripts/setup.sh), so tool versions live only in that repo's
# mise.toml.
#
# Ubuntu 24.04 (noble) because repos' mise.toml [bootstrap.packages] use noble
# apt names (e.g. libasound2t64); Debian would not resolve them.
FROM mcr.microsoft.com/devcontainers/base:ubuntu-24.04

# mise's node >= 26 links against libatomic, which the slim base does not ship.
RUN apt-get update \
    && apt-get -y install --no-install-recommends libatomic1 \
    && rm -rf /var/lib/apt/lists/*

# openssh-server for SSH access over `docker exec` (sshd -i, no daemon, no
# port): editors and terminals on the host connect with a ProxyCommand. The
# adopting repo sets up keys and config on start. Host keys are NOT baked in
# (every container would share them): generate them with `ssh-keygen -A`.
RUN apt-get update \
    && apt-get -y install --no-install-recommends openssh-server \
    && rm -f /etc/ssh/ssh_host_* \
    && rm -rf /var/lib/apt/lists/*

# mise system-wide so every user and every shell (interactive or not) finds it.
RUN curl -fsSL https://mise.run | MISE_INSTALL_PATH=/usr/local/bin/mise sh -

# GitHub release downloads (bun, node) can be slow; mise's default 30s HTTP
# timeout aborts `mise install` mid-create. Baked as ENV (not containerEnv in
# devcontainer.json) because DevPod does not apply containerEnv to containers.
ENV MISE_HTTP_TIMEOUT=300

# Docker CLI + compose plugin, pinned: they talk to the HOST podman/docker
# socket that repos mount at /var/run/docker.sock (sibling containers — no
# daemon runs inside this image). Repos whose devcontainer.json mount the
# socket get `docker` and `docker compose` for free; others are unaffected.
RUN curl -fsSL "https://download.docker.com/linux/static/stable/x86_64/docker-27.5.1.tgz" \
        | tar -xz -C /usr/local/bin --strip-components=1 docker/docker \
    && mkdir -p /usr/local/lib/docker/cli-plugins \
    && curl -fsSL "https://github.com/docker/compose/releases/download/v2.34.0/docker-compose-linux-x86_64" \
        -o /usr/local/lib/docker/cli-plugins/docker-compose \
    && chmod +x /usr/local/lib/docker/cli-plugins/docker-compose \
    && docker --version && docker compose version

# chezmoi, pinned + checksum-verified: applies each user's personal dotfiles
# (shell, editor, agent settings, secrets from their secret store) when
# DOTFILES_REPO is set — see setup-dotfiles.sh. Baked so the first apply
# needs no tool download before the dotfiles can install their own tools.
ARG CHEZMOI_VERSION=2.74.2
ARG CHEZMOI_SHA256=5554b112f18c8f1b9194385950922ee3303703a977f3752d4637d3138516ae05
RUN curl -fsSL "https://github.com/twpayne/chezmoi/releases/download/v${CHEZMOI_VERSION}/chezmoi-linux-amd64" \
        -o /usr/local/bin/chezmoi \
    && echo "${CHEZMOI_SHA256}  /usr/local/bin/chezmoi" | sha256sum -c - \
    && chmod +x /usr/local/bin/chezmoi \
    && chezmoi --version

# pass-cli (if a user's dotfiles install it) has no keyring in a container:
# keep its session key on disk, next to the session (mount a volume at
# /root/.local/share/proton-pass-cli to keep the login across rebuilds).
ENV PROTON_PASS_KEY_PROVIDER=fs

# zsh as login shell for root (the remoteUser declared in each app's
# devcontainer.json). The base image ships oh-my-zsh at /root/.oh-my-zsh; its
# `mise` plugin runs `eval "$(mise activate zsh)"` for interactive shells.
# A user's dotfiles may replace this .zshrc.
RUN usermod -s /usr/bin/zsh root
COPY zshrc /root/.zshrc

# `ws`: cd into the workspace or a project in it (Tab completes), for every
# user's zsh (also with their own dotfiles' .zshrc). _ws goes to a fpath dir
# that zsh searches by default, so compinit picks it up.
COPY ws.zsh /etc/zsh/ws.zsh
COPY _ws /usr/local/share/zsh/site-functions/_ws
RUN printf '\n# DCC dev container: ws command\nsource /etc/zsh/ws.zsh\n' >> /etc/zsh/zshrc

# Non-interactive shells (`devpod ssh <ws> -- cmd`) never read .zshrc, so put
# mise on their PATH too and give them a usable HOME.
COPY setup-dotfiles.sh /usr/local/bin/setup-dotfiles
COPY setup-workspace.sh /usr/local/bin/setup-workspace
RUN printf 'export HOME="${HOME:-/root}"\nexport PATH="/usr/local/bin:/root/.local/share/mise/shims:$PATH"\n' > /etc/zsh/zshenv
