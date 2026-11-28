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

# Re-own baked dirs after UID/GID remap so hermes can read/write.
# Skip when runtime matches build defaults (1000:1000) for instant startup.
if [ "$HERMES_UID" != "1000" ] || [ "$HERMES_GID" != "1000" ]; then
    chown -R hermes:hermes /opt/hermes /opt/hermes-state
fi

# Re-seed state from compressed baked seed if host mount is empty (xmbshwll pattern).
HERMES_HOME="${HERMES_HOME:-/opt/hermes-state}"
HERMES_SEED_FILE="${HERMES_SEED_FILE:-/opt/hermes-seed.tar.gz}"
if [ -f "$HERMES_SEED_FILE" ] && [ -z "$(ls -A "$HERMES_HOME" 2>/dev/null)" ]; then
    runuser -u hermes -- tar -xzf "$HERMES_SEED_FILE" -C "$HERMES_HOME"
fi

exec runuser -u hermes -- /usr/local/bin/hermes "$@"
