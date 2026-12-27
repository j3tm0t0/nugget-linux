# X68000: linux-pro68k's bFLT toolchain
CONFIG_CROSS_COMPILER_PREFIX="m68k-buildroot-uclinux-uclibc-"
CONFIG_FREE=y
CONFIG_TOP=y
CONFIG_LN=y
# (gcc joins byte stores into words at odd addresses else: an address error)
CONFIG_EXTRA_CFLAGS="-msep-data -fno-common -m68000 -fno-store-merging"
