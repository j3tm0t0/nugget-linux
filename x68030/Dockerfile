# Build environment for the X68030: Debian's m68k cross compiler and glibc
# (the 68030 Macs' programs, mac030/, are built with the same), e2fsprogs.
FROM debian:trixie
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
 build-essential gcc-m68k-linux-gnu g++-m68k-linux-gnu binutils-m68k-linux-gnu libc6-dev-m68k-cross \
 bison flex libssl-dev libelf-dev bc xz-utils cpio curl ca-certificates git rsync file python3 \
 wget unzip cmake libncurses-dev patch e2fsprogs && rm -rf /var/lib/apt/lists/*
WORKDIR /work
