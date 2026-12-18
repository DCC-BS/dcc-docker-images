# Shared dev container image

Pre-built dev container base for DCC-BS repos: **build once here, every repo
references it by name**. Published as
`ghcr.io/dcc-bs/dcc-docker-images/devcontainer:24.04` (plus rolling `latest`)
by `.github/workflows/docker-publish.yml` (manual `workflow_dispatch`).

The devcontainer spec has no include/extends, so repos cannot reference this
directory's files directly — they reference the *image* and copy the
*template*:

```
devcontainer/
├── Dockerfile            # the image source (context = this dir)
├── setup-dotfiles.sh     # baked to /usr/local/bin/setup-dotfiles
├── setup-workspace.sh    # baked to /usr/local/bin/setup-workspace
├── zshrc                 # baked to /root/.zshrc
├── ws.zsh, _ws           # `ws` command + completion (/etc/zsh, zsh site-functions)
├── template/devcontainer.json  # copy into <repo>/.devcontainer/, fill REPO-SPECIFIC fields
└── README.md
```

## What the image contains

- `mcr.microsoft.com/devcontainers/base:ubuntu-24.04` (noble — repos' apt
  bootstrap packages use noble names) + `libatomic1` (needed by mise node ≥ 26)
- mise at `/usr/local/bin/mise` — tools themselves are NOT baked in; each repo
  installs them from its own `mise.toml` at create time
- zsh as root's login shell, oh-my-zsh (shipped by the base image) with the
  `mise` plugin, fish-style completion menu
- `ws` (zsh): `ws` jumps to the workspace root, `ws <project>` into a
  project (Tab completes), `~ws/…` works in any path. Needs
  `DEVCONTAINER_WORKSPACE`, set by the adopting devcontainer.json.
- `/etc/zsh/zshenv`: mise shims on `PATH` + `HOME` fallback for
  non-interactive shells (`devpod ssh <ws> -- cmd`)
- chezmoi (pinned, checksum-verified) and `/usr/local/bin/setup-dotfiles`:
  applies the user's personal dotfiles when `DOTFILES_REPO` is set (see
  below); `PROTON_PASS_KEY_PROVIDER=fs` for dotfiles that use pass-cli
- `openssh-server`, without host keys and without a running daemon: for
  SSH over `docker exec` (`sshd -i` as the client's ProxyCommand). The
  adopting repo generates host keys (`ssh-keygen -A`) and sets up
  authorized keys on start.
- Docker CLI + compose plugin (pinned): used against a host podman/docker
  socket mounted at `/var/run/docker.sock` by repos that need it (sibling
  containers; no daemon inside this image)
- `/usr/local/bin/setup-workspace`: create-time bootstrap run by
  `postCreateCommand` — `mise trust`, `mise install`,
  `mise bootstrap packages apply`, GitHub host key. All steps key
  off the adopting repo's `mise.toml` in the workspace root, so the script
  itself has nothing repo-specific. A repo needing extra bootstrap steps
  points `postCreateCommand` at its own script that calls this one first.

## Personal dotfiles (opt-in, user-side)

The image is user-neutral. Everything personal — shell, editor, tools, coding
agent settings **and secrets** — comes from the user's own
[chezmoi](https://www.chezmoi.io/) repo. Set on the host, before creating
the container:

```sh
export DOTFILES_REPO=https://github.com/<you>/<dotfiles>.git   # DOTFILES_BRANCH optional
```

`devcontainer.json` passes it in (`remoteEnv` → `${localEnv:DOTFILES_REPO}`);
`postStartCommand` runs the baked `setup-dotfiles`: `chezmoi init --apply` on
the first start, `chezmoi update` on later starts. Unset: nothing happens.
chezmoi errors are reported but never fail the container start.

If the container keeps parts of your home in docker volumes (e.g.
`~/.claude`, `~/.config/gh`), put `safe = false` in your dotfiles'
`.chezmoi.toml.tmpl`. Otherwise chezmoi's "temp file + rename" writes fail
with `invalid cross-device link`.

**Secrets** are rendered by chezmoi templates from a secret store, never
committed and never copied from the host. Example with Proton Pass: one item
whose custom fields become environment variables
(`CLAUDE_CODE_OAUTH_TOKEN`, `GH_TOKEN`, `ZAI_API_KEY`, …), see
[swordbreaker/dotfiles-bs-dev](https://github.com/swordbreaker/dotfiles-bs-dev).
Log in to pass-cli once per machine inside the container (the session lives
in the `devcontainer-pass-cli` volume), with a personal access token that can
only read a dedicated vault, then `chezmoi apply`.

Do **not** put files that tools rewrite at runtime under chezmoi or sync them
from the host (`~/.claude/.credentials.json`, `~/.claude.json`, omp's
`agent.db`, gh's `hosts.yml`): OAuth refresh tokens are single-use, so a copy
goes stale as soon as the original refreshes. Use long-lived tokens in
environment variables instead (`claude setup-token` →
`CLAUDE_CODE_OAUTH_TOKEN`).

## Adopting in a repo

The devcontainer spec has no include/extends, so each repo carries its own
`.devcontainer/` — but it is a single file:

1. Copy `template/devcontainer.json` to `<repo>/.devcontainer/devcontainer.json`
   and fill the `REPO-SPECIFIC` fields (name, forwardPorts, extensions).
   Everything else — image, mounts, `runArgs`, `remoteEnv`, lifecycle commands — stays as-is.

Nothing else: no Dockerfile, no setup script, no host script. Creating the
workspace pulls the shared image; `postCreateCommand` runs the baked
`setup-workspace`, which installs the repo's tools from its `mise.toml`; each
user gets their own dotfiles if they set `DOTFILES_REPO`.

Why this split: the image carries what is identical for every repo; `mise.toml`
carries what is repo-specific (tool versions, OS packages); the user's own
setup lives in their dotfiles, opt-in per user.

## Creating workspaces — use the git URL

```sh
devpod up git@github.com:OWNER/REPO.git --ide vscode   # or: --ide zed
```

DevPod clones the repo into a container-managed volume; the host checkout is
never touched.

**Never create the workspace from the local folder** (`devpod up .`) with a
rootless Podman provider: DevPod bind-mounts the working tree and its
create-time sync writes through the mount as container-root, which maps to
your *subuid* — not your user. Every file it touches becomes unwritable on the
host, and every later `up` of that workspace re-syncs the mount. If it already
happened:

```sh
devpod delete <workspace>                          # remove the workspace
sudo chown -R $(id -un):$(id -gn) <repo>           # reclaim the host files
```

The IDE is independent of the content source and can be attached or changed
afterwards on an existing workspace (named after the repo folder):

```sh
devpod up <workspace> --ide zed      # reopen with Zed
devpod ide use zed <workspace>       # or make it the default, then `devpod up <workspace>`
```

Two naming/caching gotchas when creating from `URL@branch`:

- The workspace is named after the **branch** segment (`URL@features/foo` →
  workspace `foo`). If a workspace with that name already exists, DevPod does
  **not** create a new one — it re-targets the existing workspace's source and
  rebuilds in place. Deleting the workspace first avoids surprise takeovers.
- `devpod delete` does **not** purge DevPod's content cache under
  `~/.devpod/agent/contexts/default/workspaces/<name>/content`. Recreating a
  same-named workspace can then check out a **stale clone of a different repo**
  (branch names collide across repos, so the cache "fits"). Purge it manually
  before recreating for another repo:

  ```sh
  podman run --rm --security-opt label=disable \
      -v ~/.devpod/agent/contexts/default/workspaces/<name>:/c alpine:3 \
      sh -c 'rm -rf /c/* /c/.[!.]*'
  ```

## Publishing

Run the `Build and Publish Docker Image` workflow (`workflow_dispatch`). It
publishes both images (`mise` and `devcontainer`). Tags:

- `24.04` — the pinned tag repos reference; rolling (re-pushed on publish).
  Bump to `24.05` for breaking changes and let repos migrate deliberately.
- `latest` — rolling, for experimentation.

Build it locally with:

```sh
docker build -t ghcr.io/dcc-bs/dcc-docker-images/devcontainer:24.04 ./devcontainer
```
