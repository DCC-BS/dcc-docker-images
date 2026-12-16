#!/usr/bin/env bash
# Applies the user's personal chezmoi dotfiles: shell, editor, tools and
# coding-agent settings, plus secrets the dotfiles fetch from a secret store
# (e.g. Proton Pass via pass-cli). Baked to /usr/local/bin/setup-dotfiles and
# run by postStartCommand (and setup-workspace).
#
# Opt-in per user through environment variables, passed from the host by
# devcontainer.json (remoteEnv: "${localEnv:DOTFILES_REPO}"):
#   DOTFILES_REPO    chezmoi source repo (URL or GitHub user/repo). Unset: no-op.
#   DOTFILES_BRANCH  optional branch.
#
# First run: `chezmoi init --apply`. Later runs: `chezmoi update` (pull +
# apply, regenerating the chezmoi config), so dotfile changes reach existing
# containers on the next start.
# Never fails the container start: errors are reported and skipped.
set -uo pipefail

repo=${DOTFILES_REPO:-}
if [[ -z $repo ]]; then
    echo "setup-dotfiles: DOTFILES_REPO is not set, no personal dotfiles applied."
    exit 0
fi

export PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:$PATH"
source_dir=$(chezmoi source-path 2>/dev/null || echo "$HOME/.local/share/chezmoi")

if [[ -d $source_dir/.git ]]; then
    echo "setup-dotfiles: updating $source_dir"
    # --init: also regenerate the config from the dotfiles' .chezmoi.toml.tmpl,
    # so changes to it reach existing containers.
    chezmoi update --init --force --no-tty
else
    echo "setup-dotfiles: chezmoi init $repo"
    chezmoi init --apply --force --no-tty ${DOTFILES_BRANCH:+--branch "$DOTFILES_BRANCH"} "$repo"
fi
status=$?
if ((status != 0)); then
    echo "setup-dotfiles: chezmoi failed (exit $status); continuing without (all) dotfiles." >&2
fi
exit 0
