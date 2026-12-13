# Ansible runner: ansible-core, ansible-lint, Molecule, the SSM connection plugin
# and the docker CLI (for the local docker connection and Molecule).
FROM python:3.13-slim-bookworm
ARG DOCKER_CLI_VERSION=29.10.2
ARG SSM_PLUGIN_VERSION=1.2.896.0
ARG AWS_CLI_VERSION=2.42.1
RUN apt-get update \
 && apt-get install -y --no-install-recommends git curl ca-certificates unzip \
 && curl -fsSL "https://download.docker.com/linux/static/stable/x86_64/docker-${DOCKER_CLI_VERSION}.tgz" \
    | tar xz -C /usr/local/bin --strip-components=1 docker/docker \
 && curl -fsSL -o /tmp/ssm.deb "https://s3.amazonaws.com/session-manager-downloads/plugin/${SSM_PLUGIN_VERSION}/ubuntu_64bit/session-manager-plugin.deb" \
 && dpkg -i /tmp/ssm.deb && rm /tmp/ssm.deb \
 && curl -fsSL -o /tmp/awscli.zip "https://awscli.amazonaws.com/awscli-exe-linux-x86_64-${AWS_CLI_VERSION}.zip" \
 && unzip -q /tmp/awscli.zip -d /tmp && /tmp/aws/install && rm -rf /tmp/aws /tmp/awscli.zip \
 && apt-get clean && rm -rf /var/lib/apt/lists/*
COPY requirements.txt requirements.yml /tmp/
RUN pip install --no-cache-dir -r /tmp/requirements.txt \
 && ansible-galaxy collection install -r /tmp/requirements.yml -p /usr/share/ansible/collections
WORKDIR /work
