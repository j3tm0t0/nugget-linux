# Build environment for the X68030 port: Debian's m68k cross compiler (for
# the kernel, the boot loader and musl), e2fsprogs for the root disk.
FROM debian:trixie
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
 build-essential gcc-m68k-linux-gnu binutils-m68k-linux-gnu bison flex libssl-dev \
 libelf-dev bc xz-utils cpio curl ca-certificates git rsync file python3 wget unzip \
 libncurses-dev patch e2fsprogs && rm -rf /var/lib/apt/lists/*
WORKDIR /work
