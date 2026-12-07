FROM ubuntu:26.04

ARG UID=1000
ARG GID=1000

ENV DEBIAN_FRONTEND=noninteractive \
    NVM_DIR=/home/pi/.nvm \
    PATH="/home/pi/.local/bin:${PATH}"

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    git \
    build-essential \
    ripgrep \
    fd-find \
    jq \
    python3 \
    && rm -rf /var/lib/apt/lists/*

# Create pi group/user matching host UID/GID (reusing/freeing conflicting IDs if present)
RUN set -e; \
    existing_user="$(getent passwd "${UID}" | cut -d: -f1 || true)"; \
    if [ -n "${existing_user}" ] && [ "${existing_user}" != "pi" ]; then \
        userdel -r "${existing_user}" 2>/dev/null || userdel "${existing_user}"; \
    fi; \
    existing_group="$(getent group "${GID}" | cut -d: -f1 || true)"; \
    if [ -z "${existing_group}" ]; then \
        groupadd -g "${GID}" pi; \
    elif [ "${existing_group}" != "pi" ]; then \
        groupmod -n pi "${existing_group}"; \
    fi; \
    useradd -m -s /bin/bash -u "${UID}" -g "${GID}" pi

USER pi
WORKDIR /home/pi

# Install nvm, Node.js 26, and pi-coding-agent
RUN curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.41.0/install.sh | bash \
    && . "$NVM_DIR/nvm.sh" \
    && nvm install 26 \
    && nvm alias default 26 \
    && npm install -g --ignore-scripts @earendil-works/pi-coding-agent \
    && node -v \
    && npm -v

# Install uv via Astral's standalone installer into /home/pi/.local/bin
RUN curl -LsSf https://astral.sh/uv/install.sh | sh \
    && /home/pi/.local/bin/uv --version

RUN mkdir -p /home/pi/.pi/agent

COPY --chown=pi:pi models.json /home/pi/.pi/agent/models.json
COPY --chown=pi:pi settings.json /home/pi/.pi/agent/settings.json

USER root
RUN printf '#!/usr/bin/env bash\nset -e\nexport PATH="/home/pi/.local/bin:${PATH}"\nexport NVM_DIR="/home/pi/.nvm"\n[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"\nexec pi "$@"\n' > /usr/local/bin/pi-entrypoint.sh \
    && chmod +x /usr/local/bin/pi-entrypoint.sh

USER pi
WORKDIR /workspace
ENTRYPOINT ["/usr/local/bin/pi-entrypoint.sh"]
