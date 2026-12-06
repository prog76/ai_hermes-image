# Slim Hermes Agent — single stage, ubuntu:26.10, network-only build.
# Matches official Hermes layout: runtime at /opt/hermes, state at /opt/data.
# All install + cleanup in ONE RUN step so deleted build-time files
# (node_modules, tests, apt caches) never reach the final image —
# no additive-layer bloat.
#
# Runtime (/opt/hermes) is baked, never mounted.
# State (/opt/data) is host-mountable; entrypoint re-seeds it
# from /opt/hermes-seed.tar.gz if empty (xmbshwll pattern).
#
# Build: docker --context public build -t hermes-agent:slim .
# Compose: mount empty host dir over /opt/data only.

# Build SQLite against the same Python base used at runtime. The Python image
# ships Python 3.14.9; replacing its SQLite shared library keeps Python on the
# slim system interpreter while satisfying Hermes' SQLite 3.51 requirement.
FROM python:3.14.9-slim-trixie AS sqlite-builder

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential \
        ca-certificates \
        wget \
        xz-utils \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /tmp/sqlite
RUN wget -q https://www.sqlite.org/2026/sqlite-autoconf-3510300.tar.gz \
    && tar -xzf sqlite-autoconf-3510300.tar.gz \
    && cd sqlite-autoconf-3510300 \
    && ./configure --prefix=/usr/local --enable-fts5 --enable-rtree \
    && make -j"$(nproc)" \
    && make install

FROM python:3.14.9-slim-trixie

ARG HERMES_TAG=v0.23.6

ENV DEBIAN_FRONTEND=noninteractive
ENV HERMES_TAG=${HERMES_TAG}
ENV HERMES_RUNTIME_DIR=/opt/hermes/tools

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
    && mkdir -p /usr/local/lib/pkgconfig \
    && echo /usr/local/lib > /etc/ld.so.conf.d/usr-local.conf \
    && ldconfig \
    && sed -i 's/^UID_MAX\s\+60000/UID_MAX 4294967295/' /etc/login.defs \
    && sed -i 's/^GID_MAX\s\+60000/GID_MAX 4294967295/' /etc/login.defs \
    && groupadd --non-unique --gid 1000 hermes \
    && useradd --non-unique --uid 1000 -m -g hermes -s /bin/bash hermes \
    && mkdir -p /opt/hermes /opt/data /opt/hermes-seed \
    && chown hermes:hermes /opt/hermes /opt/data \
    && chown hermes:hermes /opt

# Use SQLite 3.51.3 from the builder with the slim system Python runtime.
COPY --from=sqlite-builder /usr/local/bin/sqlite3 /usr/local/bin/sqlite3
COPY --from=sqlite-builder /usr/local/lib/libsqlite3.so* /usr/local/lib/
COPY --from=sqlite-builder /usr/local/include/sqlite3*.h /usr/local/include/
COPY --from=sqlite-builder /usr/local/lib/pkgconfig/sqlite3.pc /usr/local/lib/pkgconfig/sqlite3.pc
RUN ldconfig

# Keep the Hermes install and Webapp build cacheable independently of the
# base system layer. Remove the installer, Git history, and temporary frontend
# workspace in this same layer, so they do not add to the final image size.
# Strip Node's non-runtime ELF symbols and remove its duplicate bundled npm.
# Update PM's tree digest for the transformed package; retain the archive pin.
RUN apt-get update \
    && apt-get install -y --no-install-recommends binutils \
    && rm -rf /var/lib/apt/lists/* \
    && env -u HTTP_PROXY -u HTTPS_PROXY -u ALL_PROXY -u http_proxy -u https_proxy -u all_proxy \
        curl --noproxy '*' -fsSL --retry 5 --retry-all-errors --retry-delay 2 --connect-timeout 15 --max-time 120 \
        "https://raw.githubusercontent.com/NousResearch/hermes-agent/${HERMES_TAG}/scripts/install.sh" -o /tmp/install.sh \
    && env -u HTTP_PROXY -u HTTPS_PROXY -u ALL_PROXY -u http_proxy -u https_proxy -u all_proxy \
        su hermes -c "bash /tmp/install.sh --branch '${HERMES_TAG}' --skip-browser --skip-computer-use --non-interactive --dir /opt/hermes --hermes-home /opt/data" \
    && su hermes -c 'HOME=/opt/data HERMES_HOME=/opt/data /opt/hermes/.hermes/bin/hermes webapp --build-only' \
    && su hermes -c 'HOME=/opt/data HERMES_HOME=/opt/data /opt/hermes/.hermes/bin/hermes pm install --without chromium --without cua-driver' \
    && node_bin="$(find /opt/hermes/tools -maxdepth 3 -type f -path '*/node-*/bin/node' -print -quit)" \
    && test -n "$node_bin" \
    && strip --strip-unneeded "$node_bin" \
    && node_dir="$(dirname "$(dirname "$node_bin")")" \
    && rm -rf "$node_dir/lib/node_modules/npm" "$node_dir/bin/npm" "$node_dir/bin/npx" \
        "$node_dir/share/doc" "$node_dir/share/man" \
    && test "$("$node_bin" --version)" = "v$(python3 -c 'import json; print(json.load(open("/opt/hermes/tools/facts.json"))["packages"]["node"]["version"])')" \
    && PYTHONPATH=/opt/hermes python3 -c 'import json; from pathlib import Path; from pm.store import tree_digest; p=Path("/opt/hermes/tools/facts.json"); d=json.loads(p.read_text()); e=Path("/opt/hermes/tools")/d["packages"]["node"]["entry"]; d["packages"]["node"]["digest"]=tree_digest(e); p.write_text(json.dumps(d,indent=2,sort_keys=True)+"\n")' \
    && apt-get purge -y --auto-remove binutils \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    && su hermes -c 'HOME=/opt/data HERMES_HOME=/opt/data /opt/hermes/.hermes/bin/hermes pm doctor' \
    && chown root:root /opt \
    && rm -f /tmp/install.sh \
    && rm -rf /opt/data/cache/pnpm/store /opt/data/cache/uv \
    && rm -rf /home/hermes/.local/share/uv /home/hermes/.cache \
    && rm -rf /opt/hermes/.git \
    && find /opt/hermes -maxdepth 3 -type d \( -name 'chromium-*' -o -name 'agent-browser-*' -o -name 'cua-driver*' -o -name 'camoufox-*' -o -name 'playwright-*' -o -name 'computer-use-*' \) -exec rm -rf {} + \
    && rm -rf /opt/hermes/node_modules /opt/hermes/tests /opt/hermes/optional-skills /opt/hermes/.build/webapp-workspace \
    && find /opt/data/installs -name facts.json -exec chown hermes:hermes {} + \
    && find /opt/data -mindepth 1 -maxdepth 1 -exec mv -t /opt/hermes-seed/ {} + \
    && tar -czf /opt/hermes-seed.tar.gz -C /opt/hermes-seed . \
    && rm -rf /opt/hermes-seed \
    && mkdir -p /opt/hermes/bin \
    && cp /opt/hermes/.hermes/bin/hermes /opt/hermes/bin/hermes \
    && chmod +x /opt/hermes/bin/hermes \
    && python3 --version \
    && python3 -c 'import sqlite3; assert sqlite3.sqlite_version == "3.51.3", sqlite3.sqlite_version'

ENV HERMES_HOME=/opt/data
ENV HERMES_INSTALL_DIR=/opt/hermes
ENV HERMES_RUNTIME_DIR=/opt/hermes/tools
ENV HERMES_PYTHON=/usr/local/bin/python3
ENV HERMES_SEED_FILE=/opt/hermes-seed.tar.gz
ENV UV_NO_CACHE=1

ENV PATH="/opt/hermes/bin:/opt/hermes/.venv/bin:/usr/local/bin:/usr/local/sbin:/usr/sbin:/usr/bin:/sbin:/bin:/opt/hermes/tools/python-*/bin"
ENV HOME="/opt/data"
WORKDIR /opt/data
USER root
COPY entrypoint.sh /usr/local/bin/hermes-entrypoint
RUN chmod +x /usr/local/bin/hermes-entrypoint
ENTRYPOINT ["/usr/local/bin/hermes-entrypoint"]
CMD ["gateway", "run"]
