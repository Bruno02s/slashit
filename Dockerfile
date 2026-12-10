# SPDX-License-Identifier: MPL-2.0
# Environment that compiles SlashIt and runs it from a container. Used through
# compose.yaml; see "Run in a container" in README.md.
#
# The image holds the toolchain and a copy of the source. The application is
# compiled when the container starts, so Cargo's downloads and build output live
# in volumes and survive image rebuilds.

# No Node version is pinned by the project (package.json only drives the legacy
# Playwright suite), so this is the current LTS line.
FROM node:22-bookworm-slim AS node

# The distribution CI builds on.
FROM ubuntu:22.04

# Match the host user, so the container can open the host's display sockets.
ARG USER_ID=1000
ARG GROUP_ID=1000

# The first four packages mirror .github/actions/linux-build-deps. The rest is
# what a hosted runner already has, plus a session bus, software OpenGL and a font.
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        libwebkit2gtk-4.1-dev \
        libgtk-3-dev \
        libayatana-appindicator3-dev \
        librsvg2-dev \
        build-essential \
        ca-certificates \
        curl \
        dbus \
        file \
        fonts-dejavu-core \
        git \
        libgl1-mesa-dri \
        pkg-config \
    && rm -rf /var/lib/apt/lists/*

COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

# Same version and digest as .github/actions/install-trunk; bump them together.
ARG TRUNK_VERSION=0.22.0
ARG TRUNK_SHA256=f78c1989240c56592d8cfc4df5cc27399a3ff66a3f9cc819e16f1e3d809ce7c2
# Same version and digest as .github/actions/install-tauri-tools.
ARG TAURI_CLI_VERSION=2.12.1
ARG TAURI_CLI_SHA256=04ef3a9a2ed7b7dc479bef08ab40deee80065c99fc778f79ebce775eb72bbeff

RUN set -eu; \
    cd "$(mktemp -d)"; \
    curl --fail --silent --show-error --location --retry 3 --output trunk.tar.gz \
        "https://github.com/trunk-rs/trunk/releases/download/v${TRUNK_VERSION}/trunk-x86_64-unknown-linux-gnu.tar.gz"; \
    curl --fail --silent --show-error --location --retry 3 --output tauri.tgz \
        "https://github.com/tauri-apps/tauri/releases/download/tauri-cli-v${TAURI_CLI_VERSION}/cargo-tauri-x86_64-unknown-linux-gnu.tgz"; \
    echo "${TRUNK_SHA256}  trunk.tar.gz" | sha256sum --check --strict -; \
    echo "${TAURI_CLI_SHA256}  tauri.tgz" | sha256sum --check --strict -; \
    tar -xzf trunk.tar.gz -C /usr/local/bin trunk; \
    tar -xzf tauri.tgz -C /usr/local/bin cargo-tauri; \
    rm -rf "$PWD"

RUN groupadd --non-unique --gid "${GROUP_ID}" slashit \
    && useradd --non-unique --uid "${USER_ID}" --gid "${GROUP_ID}" --create-home --shell /bin/bash slashit

ENV RUSTUP_HOME=/usr/local/rustup \
    CARGO_HOME=/usr/local/cargo \
    PATH=/usr/local/cargo/bin:$PATH

# Every directory a volume is mounted on must exist and belong to the user
# beforehand: a new named volume takes its ownership from the image.
RUN install -d -o slashit -g slashit \
        /usr/local/rustup /usr/local/cargo /usr/local/cargo/registry /usr/local/cargo/git \
        /workspace /workspace/target \
        /home/slashit/.cache /home/slashit/.npm /home/slashit/.config \
        /home/slashit/.local /home/slashit/.local/share \
    && install -d -o slashit -g slashit -m 0700 /tmp/slashit-runtime

USER slashit
WORKDIR /workspace

# The toolchain comes from rust-toolchain.toml. This layer is rebuilt only when
# that file changes.
COPY --chown=slashit:slashit rust-toolchain.toml ./
RUN curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 https://sh.rustup.rs \
        | sh -s -- -y --no-modify-path --profile minimal --default-toolchain none \
    && rustup toolchain install --no-self-update \
    && rustup target add wasm32-unknown-unknown

COPY --chown=slashit:slashit . .

ENTRYPOINT ["/workspace/docker/entrypoint.sh"]
CMD ["/workspace/docker/start.sh"]
