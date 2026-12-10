#!/bin/sh
# SPDX-License-Identifier: MPL-2.0
# Picks the display the host shared with the container (see compose.yaml), then
# runs the command inside a private D-Bus session.
set -eu

export XDG_RUNTIME_DIR=/tmp/slashit-runtime

# compose.yaml mounts /dev/null here when the host has no Wayland session, so
# only a socket counts.
if [ -S "$XDG_RUNTIME_DIR/wayland-0" ]; then
    export WAYLAND_DISPLAY=wayland-0
else
    unset WAYLAND_DISPLAY
fi

exec dbus-run-session -- "$@"
