#!/bin/bash
set -euo pipefail

# Remap hermes UID/GID to match host at runtime (from .env via compose).
HERMES_UID="${HERMES_UID:-1000}"
HERMES_GID="${HERMES_GID:-1000}"

if [ "$(id -g hermes)" != "$HERMES_GID" ]; then
    groupmod --non-unique -g "$HERMES_GID" hermes
fi
if [ "$(id -u hermes)" != "$HERMES_UID" ]; then
    usermod --non-unique -u "$HERMES_UID" hermes
fi

# Re-own the baked runtime only when a UID/GID remap actually changed it.
# Never recursively chown /opt/data: it may be a large host-mounted home.
if [ "$(stat -c '%u:%g' /opt/hermes)" != "$HERMES_UID:$HERMES_GID" ]; then
    chown -R hermes:hermes /opt/hermes
fi

# Re-seed state from compressed baked seed if host mount is empty (xmbshwll pattern).
HERMES_HOME="${HERMES_HOME:-/opt/data}"
HERMES_SEED_FILE="${HERMES_SEED_FILE:-/opt/hermes-seed.tar.gz}"
if [ -f "$HERMES_SEED_FILE" ] && [ -z "$(ls -A "$HERMES_HOME" 2>/dev/null)" ]; then
    runuser -u hermes -- tar -xzf "$HERMES_SEED_FILE" -C "$HERMES_HOME"
fi

HERMES_BIN=/opt/hermes/bin/hermes

exec runuser -u hermes -- "$HERMES_BIN" "$@"
