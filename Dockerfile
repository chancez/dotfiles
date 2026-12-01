# syntax=docker/dockerfile:1
FROM ubuntu:24.04

# ARG is only set at build time, ENV persists to runtime
ARG DEBIAN_FRONTEND=noninteractive
ENV TZ=America/Los_Angeles

# Only what mise needs to start. Every other system package is a [bootstrap.packages] entry in
# config.linux.toml, installed by `mise bootstrap` below.
RUN apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates curl git sudo && \
    rm -rf /var/lib/apt/lists/*

# Setup my user
RUN useradd -r -s /bin/bash chance --create-home --uid 999 && \
    echo "chance ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/chance

USER chance
WORKDIR /home/chance

RUN curl https://mise.run | sh && ~/.local/bin/mise --version

# Put mise + its shims on PATH (matching how the real machine uses shims, not `mise activate`).
ENV PATH="/home/chance/.local/bin:/home/chance/.local/share/mise/shims:${PATH}"

# git/.gitconfig rewrites github.com https URLs to ssh once the dotfiles step links it, which
# would make every later clone need an SSH agent. Everything fetched here is public, so build
# steps skip the global gitconfig. ARG keeps this out of the runtime environment.
ARG GIT_CONFIG_GLOBAL=/dev/null

# Under Docker Desktop, mise's default parallelism corrupts release downloads (checksum
# mismatches on files that download fine on their own).
ARG MISE_JOBS=4

# Download and build caches the installs leave behind, about half the image otherwise. They
# have to go in the RUN that wrote them: deleting them in a later layer frees nothing. The Go
# module cache is read-only, hence the chmod.
ARG CLEAN_CACHES="rm -rf ~/.cache/mise ~/.cache/go-build ~/.cache/aube ~/.cache/pip ~/.cache/uv ~/.cache/zig ~/.cache/sigstore-rust ~/.npm && chmod -R u+w ~/go 2>/dev/null; rm -rf ~/go"

# Cache warmer: copy only the mise config first, install packages and [tools] in their own
# layers, so editing an unrelated dotfile does not trigger a full reinstall. `mise bootstrap`
# below is the real driver; these steps are already converged by the time it runs.
COPY --chown=chance:chance ./mise /home/chance/.dotfiles/mise

# Same layout `mise bootstrap --from ... --config-dir mise/.config/mise` creates on a fresh host.
RUN mkdir -p ~/.config && ln -s ~/.dotfiles/mise/.config/mise ~/.config/mise

RUN mise bootstrap --yes --only packages

# https://mise.jdx.dev/getting-started.html#github-api-rate-limiting
RUN --mount=type=secret,id=MISE_GITHUB_TOKEN,env=MISE_GITHUB_TOKEN \
    mise install && eval "$CLEAN_CACHES"

COPY --chown=chance:chance . /home/chance/.dotfiles

RUN --mount=type=secret,id=MISE_GITHUB_TOKEN,env=MISE_GITHUB_TOKEN \
    mise bootstrap --yes && \
    # Fail the build if any dotfile is out of sync.
    mise dotfiles status --missing && \
    eval "$CLEAN_CACHES"

# An interactive login shell makes zgenom install its plugins.
RUN zsh --login --interactive

SHELL ["/bin/zsh", "--login", "--interactive", "-c"]

RUN nvim --headless "+Lazy! sync" +qa

ENV DEVCONTAINER=devctr
ENTRYPOINT ["/bin/zsh", "--login", "--interactive"]
