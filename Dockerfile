# syntax=docker/dockerfile:1
ARG YADISK_VERSION=0.1.6.1082
ARG YADISK_SHA256=7db9bab28aa82da3ec5fe36cd34c0352f515ecbe3f693dac9cfc00d67eb30c6c

# --- Stage 1: Download package ---
FROM curlimages/curl:8.24.0@sha256:7e4453d5b75226300a567e6b7b865d8c0da503d1550bbf5cd57849d69c8d9d4c AS downloader
ARG YADISK_VERSION
ARG YADISK_SHA256
ARG YADISK_DEB_URL=https://repo.yandex.ru/yandex-disk/deb/pool/main/y/yandex-disk/yandex-disk_${YADISK_VERSION}_amd64.deb
RUN curl -fsSL "${YADISK_DEB_URL}" -o /tmp/yandex-disk.deb && \
    printf '%s  %s\n' "${YADISK_SHA256}" /tmp/yandex-disk.deb > /tmp/checksum.txt && \
    sha256sum -c /tmp/checksum.txt && \
    rm -f /tmp/checksum.txt

# --- Stage 2: Runtime image ---
FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS runtime
ARG YADISK_VERSION
LABEL org.opencontainers.image.title="yandex-disk-docker" \
      org.opencontainers.image.description="Lightweight and secure Yandex.Disk CLI client in Docker" \
      ru.yandex.disk.version="${YADISK_VERSION}" \
      org.opencontainers.image.authors="Aleksey Baranovsky" \
      org.opencontainers.image.source="https://github.com/albaranovsky/yandex-disk-docker" \
      org.opencontainers.image.licenses="MIT"

ARG DEBIAN_FRONTEND=noninteractive
ENV HOME="/home/yadisk" \
    EXCLUDE="" \
    PROXY=""

# hadolint ignore=DL3008
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    --mount=type=bind,from=downloader,source=/tmp/yandex-disk.deb,target=/tmp/yandex-disk.deb \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        ca-certificates \
        tini \
        /tmp/yandex-disk.deb && \
    groupadd -g 1000 yadisk && \
    useradd -u 1000 -g 1000 -d /home/yadisk -m -s /bin/bash yadisk && \
    mkdir -p /home/yadisk/.config /data/config /data/disk && \
    chmod 755 /home/yadisk /home/yadisk/.config && \
    ln -s /data/config /home/yadisk/.config/yandex-disk && \
    ln -s /data/disk /home/yadisk/Yandex.Disk && \
    chown -R yadisk:yadisk /data /home/yadisk

COPY --chmod=755 entrypoint.sh yadisk /usr/local/bin/

USER 1000:1000

HEALTHCHECK --interval=30s --timeout=10s --start-period=30s --retries=3 \
    CMD ["yadisk", "status"]

ENTRYPOINT ["tini", "-g", "--", "entrypoint.sh"]
CMD ["yadisk", "start"]
