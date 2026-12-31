# Nugget, over linux-pro68k's configs/x68k.config and its ext2 fragment
CONFIG_INPUT=y
CONFIG_INPUT_MOUSEDEV=y
# (kmctl: the keyboard and mouse from a shell)
CONFIG_INPUT_MISC=y
CONFIG_INPUT_UINPUT=y
CONFIG_LEGACY_PTYS=y
CONFIG_LEGACY_PTY_COUNT=8
# CONFIG_KALLSYMS is not set
# CONFIG_DEBUG_KERNEL is not set
CONFIG_INITRAMFS_SOURCE="/work/rootfs.cpio"
CONFIG_BOOTPARAM_STRING="console=ttyX0,78125 console=tty0 fbcon=font:VGA8x16 x68k_video=16 loglevel=7 rdinit=/sbin/init x68k_scsi_write_id=1"
