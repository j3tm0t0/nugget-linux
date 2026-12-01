/* fbtest: mmap /dev/fb0, draw a checker in the top 64 lines, read it back. */
#include <fcntl.h>
#include <stdio.h>
#include <sys/mman.h>
#include <unistd.h>
#include <string.h>
int main(void)
{
	int fd = open("/dev/fb0", O_RDWR), i, bad = 0;
	volatile unsigned char *p;
	if (fd < 0) { perror("fb0"); return 1; }
	p = mmap(0, 0x20000, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
	if (p == MAP_FAILED) { perror("mmap"); return 1; }
	for (i = 0; i < 64 * 128; i++) p[i] = (i / 128 / 8 + i) & 1 ? 0xf0 : 0x0f;
	for (i = 0; i < 64 * 128; i++) bad += p[i] != ((i / 128 / 8 + i) & 1 ? 0xf0 : 0x0f);
	printf("fbtest: mapped at %p, %d bytes differ\n", (void *)p, bad);
	{
		static unsigned char k[64 * 128];
		int kb = 0;
		lseek(fd, 0, SEEK_SET);
		if (read(fd, k, sizeof k) != sizeof k) perror("read");
		for (i = 0; i < 64 * 128; i++) kb += k[i] != p[i];
		printf("fbtest: read() through the kernel: %d bytes differ from the mapping (k[0..3] %02x %02x %02x %02x)\n", kb, k[0], k[1], k[2], k[3]);
		/* and the other way: write() a line, look at it in the mapping */
		memset(k, 0xaa, 128);
		lseek(fd, 128 * 70, SEEK_SET);
		write(fd, k, 128);
		printf("fbtest: after write() line 70: mapping has %02x %02x\n", p[128 * 70], p[128 * 70 + 1]);
	}
	return 0;
}
