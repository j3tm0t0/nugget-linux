# X68030 (68030 MMU): BusyBox static against musl (m68k-musl-gcc, the
# build's wrapper around Debian's m68k-linux-gnu-gcc)
CONFIG_CROSS_COMPILER_PREFIX="m68k-musl-"
CONFIG_STATIC=y
CONFIG_EXTRA_CFLAGS=""
CONFIG_EXTRA_LDFLAGS=""
# CONFIG_NOMMU is not set
# init: BusyBox's (the Plus's since 0.6 is userland/nuginit.c)
CONFIG_INIT=y
CONFIG_SWAPON=y
CONFIG_SWAPOFF=y
CONFIG_MKSWAP=y
CONFIG_FEATURE_SWAPON_PRI=y
CONFIG_FREE=y
CONFIG_TOP=y
# no networking (no INET in the kernel)
# CONFIG_FEATURE_IPV6 is not set
# (musl has no GNU re_syntax_options)
# CONFIG_FEATURE_VI_REGEX_SEARCH is not set
