# Sourced from /etc/zsh/zshrc (interactive zsh). `ws`: jump into the
# workspace root, or into a project in it. Tab completes project names.
#   ws               → $DEVCONTAINER_WORKSPACE
#   ws documentation → $DEVCONTAINER_WORKSPACE/documentation
# Also a named directory: `~ws/documentation` works in any zsh path.
# DEVCONTAINER_WORKSPACE is set by the adopting devcontainer.json.
if [[ -n ${DEVCONTAINER_WORKSPACE:-} ]]; then
    hash -d ws="$DEVCONTAINER_WORKSPACE"
fi
ws() {
    if [[ -z ${DEVCONTAINER_WORKSPACE:-} ]]; then
        print -u2 "ws: DEVCONTAINER_WORKSPACE is not set (not in a DCC dev container?)"
        return 1
    fi
    cd "$DEVCONTAINER_WORKSPACE${1:+/$1}"
}
