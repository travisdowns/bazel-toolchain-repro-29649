ARG BASE_IMAGE=ubuntu:24.04
FROM ${BASE_IMAGE}

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    bash \
    ca-certificates \
    curl \
    file \
    findutils \
    git \
    grep \
    openjdk-21-jre-headless \
    unzip \
    xz-utils \
    zip \
    zstd \
 && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL -o /usr/local/bin/bazelisk \
    https://github.com/bazelbuild/bazelisk/releases/download/v1.26.0/bazelisk-linux-amd64 \
 && chmod +x /usr/local/bin/bazelisk

WORKDIR /workspace

COPY . /workspace

RUN chmod +x /workspace/repro.sh

CMD ["/workspace/repro.sh"]
