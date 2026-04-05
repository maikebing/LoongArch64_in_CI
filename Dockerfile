FROM debian:bookworm

ENV DEBIAN_FRONTEND=noninteractive

# Install QEMU system emulation packages and utilities needed for CI:
#   qemu-system-misc  - provides qemu-system-loongarch64
#   qemu-utils        - provides qemu-img and related helpers
#   wget/curl         - for downloading qcow2 images
#   netcat-openbsd    - for SSH port probing
#   openssh-client    - for connecting into the VM after boot
#   xz-utils/unzip    - for handling compressed image archives
RUN apt-get update && apt-get install -y \
    qemu-system-misc \
    qemu-utils \
    wget \
    curl \
    ca-certificates \
    xz-utils \
    unzip \
    python3 \
    netcat-openbsd \
    openssh-client \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /work

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]
