# dotfiles
My configs!

Managed entirely by [mise](https://mise.jdx.dev). Tools (`[tools]`), dotfile symlinks
(`[dotfiles]`), and macOS defaults (`[bootstrap.macos.*]`) live in
`mise/.config/mise/config.toml`; system packages (`[bootstrap.packages]`) live in the
platform files alongside it. This replaces the old GNU Stow + Brewfile setup.

System packages are split by platform: `config.macos.toml` holds brew formulae, casks, and Mac
App Store apps, and `config.linux.toml` holds apt packages. mise loads the sibling matching the
current platform because `mise/.config/mise/miserc.toml` sets `auto_env = true`.

## Pre-requisites

- zsh
- [mise](https://mise.jdx.dev/getting-started.html) (`curl https://mise.run | sh`)

Shims are put on `$PATH` directly (via `zsh/.config/zsh/paths.zsh`); `mise activate` is not
used.

`paths.zsh` is sourced once, from `.zshenv`, so every shell gets the same `$PATH`, including
non-interactive ones (`zsh -c ...`, git hooks, editor and agent subprocesses).

To make that work on macOS, `.zshenv` sets `NO_GLOBAL_RCS`. Otherwise `/etc/zprofile` runs
`path_helper` for login shells only, and only after `.zshenv`, hoisting the system
directories back to the front of `$PATH`. Instead `paths.zsh` reads the same inputs
`path_helper` does, `/etc/paths` plus `/etc/paths.d/*` (and the `manpaths` equivalents), in a
few lines of zsh, so `/etc/paths.d` drop-ins keep working with no subprocess. Login and
non-interactive shells then end up with an identical `$PATH`.

Skipping the global rc files also skips `/etc/zshrc`, so what it contributed lives here now:
`disable log` in `.zshenv`, since zsh's `log` builtin shadows `/usr/bin/log` in scripts too,
and `COMBINING_CHARS` in `options.zsh`, since it only affects line editing.

## Setup

On a new machine, install mise and bootstrap from this repo. `--config-dir` links
`~/.config/mise` to `mise/.config/mise` in the checkout, which makes it the global config:

```sh
curl https://mise.run | sh
~/.local/bin/mise bootstrap --yes \
  --from https://github.com/chancez/dotfiles.git \
  --from-dir ~/.dotfiles --config-dir mise/.config/mise
```

On Linux, prefix it with `GIT_CONFIG_GLOBAL=/dev/null` when no ssh agent is available:
`.gitconfig` rewrites github.com URLs to ssh once it is linked.

After that, `mise bootstrap --yes` re-applies the config, and `--update` pulls this repo first.

Preview first with `mise bootstrap plan`. Individual steps:

```sh
mise bootstrap dotfiles status          # verify everything is linked
mise bootstrap dotfiles apply           # symlink dotfiles (the old `stow` step)
mise bootstrap packages apply           # install system packages (brew on macOS, apt on Linux)
mise install                            # install [tools]
```

### Per-machine tools

Keep machine-specific tools (e.g. work) out of the repo and the shared `mise.lock`:

```sh
echo 'env = ["work"]' > ~/.config/mise/miserc.local.toml   # load config.work.toml on this machine
$EDITOR ~/.config/mise/config.work.toml                     # [tools] for this machine, untracked
cd ~ && mise lock --global                                  # locks them in ~/.config/mise/mise.work.lock
```

Don't use `conf.d/`: its tools share `mise.lock` and get pruned on other machines.

## Residual Homebrew

A small `brew/Brewfile` holds the few things mise's built-in Homebrew support can't do
(services, `link: false`, pkg/privileged casks). Apply it with:

```sh
brew bundle --file=~/.dotfiles/brew/Brewfile
```

## macOS defaults

Most `defaults write` settings are declarative under `[bootstrap.macos.*]` and applied by
`mise bootstrap`. The imperative leftovers (and a `killall` to apply them) are in
`macos-defaults-extras.sh`, run by the `post-defaults` bootstrap hook.

## Testing on Linux

`mise.toml` at the repo root has tasks for both test environments:

```sh
mise run docker:build    # build the devcontainer image from the working tree
mise run docker:run      # shell in it, with the current directory at /work
mise run vm:create       # lima VM (2 CPUs, 4GiB) bootstrapped from the current branch
mise run vm:ssh          # kitten ssh into it; vm:shell, vm:stop and vm:delete also exist
```

The VM clones the branch through lima's read-only home mount, so commit before `vm:create`.

## EC2 dev host

`infra/ec2` is a Terraform module for a dev host on EC2, driven by the `ec2:*` tasks in
`mise-tasks/ec2`. Settings go in `~/.local/state/dotfiles-ec2/terraform.tfvars`, outside the repo,
next to the Terraform state; `infra/ec2/terraform.tfvars.example` lists them.

```sh
mise run ec2:up          # create or update the host, with its ssh, cm and kspaces config
mise run ec2:bootstrap   # push the current branch to it and run mise bootstrap from it
mise run ec2:ssh         # kitten ssh into it
mise run ec2:status      # state, instance type and expiry
mise run ec2:stop        # stop it: the disk is kept and billed, compute is not
mise run ec2:start       # start it and wait for ssh
mise run ec2:extend      # move its expiry tag 3 months out, or to a date
mise run ec2:destroy     # delete it and the config ec2:up wrote
```

Like `vm:create`, `ec2:bootstrap` takes the branch as committed, not the working tree.
