/* SPDX-License-Identifier: GPL-2.0 */
/* between x68k-video.c and x68k-nugget.c */
struct fb_info;
struct vm_area_struct;
int x68k_nug_init(struct fb_info *info, unsigned int frame_us);
int x68k_nug_ioctl(struct fb_info *info, unsigned int cmd, unsigned long arg);
int x68k_nug_mmap(struct fb_info *info, struct vm_area_struct *vma);
bool x68k_nug_swapped(void);
void x68k_video_colors(void);
/* x68k-gvram.c */
int x68k_gvram_init(bool sixteen);
void x68k_gvram_update(int x0, int y0, int x1, int y1);
