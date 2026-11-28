# Slim Hermes Agent — single stage, ubuntu:26.10, network-only build.
# All install + cleanup in ONE RUN step so deleted build-time files
# (node_modules, tests, apt caches) never reach the final image —
# no additive-layer bloat.
#
# Runtime (/opt/hermes/hermes-agent) is baked, never mounted.
# State (/opt/hermes-state) is host-mountable; entrypoint re-seeds it
# from /opt/hermes-seed if empty (xmbshwll pattern).
#
# Build: docker --context public build -t hermes-agent:slim .
# Compose: mount empty host dir over /opt/hermes-state only.

FROM ubuntu:26.10

ARG HERMES_TAG=v0.23.4

ENV DEBIAN_FRONTEND=noninteractive
ENV HERMES_TAG=${HERMES_TAG}
ENV HERMES_RUNTIME_DIR=/opt/hermes/hermes-agent/tools

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        git \
        libatomic1 \
        ripgrep \
        sqlite3 \
        util-linux \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --non-unique --gid 1000 hermes \
    && useradd --non-unique --uid 1000 -m -g hermes -s /bin/bash hermes \
    && mkdir -p /opt/hermes /opt/hermes-state /opt/hermes-seed \
    && chown hermes:hermes /opt/hermes /opt/hermes-state \
    && curl -LsSf "https://raw.githubusercontent.com/NousResearch/hermes-agent/${HERMES_TAG}/scripts/install.sh" -o /tmp/install.sh \
    && su hermes -c "bash /tmp/install.sh --branch '${HERMES_TAG}' --skip-browser --skip-computer-use --non-interactive --dir /opt/hermes/hermes-agent --hermes-home /opt/hermes-state" \
    && rm -f /tmp/install.sh \
    && rm -rf /opt/hermes/hermes-agent/node_modules /opt/hermes/hermes-agent/tests /opt/hermes/hermes-agent/optional-skills \
    && rm -rf /opt/hermes/hermes-agent/tools/node-26.12.1-linux-x64 \
    && rm -rf /opt/hermes/hermes-agent/tools/pnpm-12.15.0-linux-x64 \
    && rm -rf /opt/hermes/hermes-agent/tools/npm-12.2.2-linux-x64 \
    && find /opt/hermes-state/installs -name facts.json -exec chown hermes:hermes {} + \
    && find /opt/hermes-state -mindepth 1 -maxdepth 1 -exec mv -t /opt/hermes-seed/ {} + \
    && tar -czf /opt/hermes-seed.tar.gz -C /opt/hermes-seed . \
    && rm -rf /opt/hermes-seed \
    && cp /opt/hermes/hermes-agent/.hermes/bin/hermes /usr/local/bin/hermes \
    && chmod +x /usr/local/bin/hermes \
    && PYTHON3_BIN="$(find /opt/hermes/hermes-agent/tools -name python3 | head -n1)" \
    && ln -sf "$PYTHON3_BIN" /usr/local/bin/python3

ENV HERMES_HOME=/opt/hermes-state
ENV HERMES_INSTALL_DIR=/opt/hermes/hermes-agent
ENV HERMES_RUNTIME_DIR=/opt/hermes/hermes-agent/tools
ENV HERMES_PYTHON=/opt/hermes/hermes-agent/tools/python-*/bin/python3
ENV HERMES_SEED_FILE=/opt/hermes-seed.tar.gz
ENV UV_NO_CACHE=1

ENV PATH="/usr/local/bin:/usr/local/sbin:/usr/sbin:/usr/bin:/sbin:/bin:/opt/hermes/hermes-agent/tools/python-*/bin"
ENV HOME="/opt/hermes-state"
WORKDIR /opt/hermes-state
USER root
COPY --chmod=755 entrypoint.sh /usr/local/bin/hermes-entrypoint
ENTRYPOINT ["/usr/local/bin/hermes-entrypoint"]
CMD ["gateway", "run"]
