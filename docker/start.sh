#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# The container's default command: compile the app, then run it.
set -eu

# Fail before a long compile if the window would have nowhere to go.
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ -z "${DISPLAY:-}" ]; then
    echo "slashit container: no display. Run \`docker compose up --build\` from a Wayland or X11 session on the host." >&2
    exit 1
fi

# A build with the frontend embedded, not `cargo tauri dev`: dev gives up if
# Trunk's server takes more than three minutes, which a first compile does.
cargo tauri build --debug --no-bundle

# As in dev.sh: avoids a WebKitGTK crash in the accessibility bridge.
export NO_AT_BRIDGE=1
exec target/debug/slashit-ui
