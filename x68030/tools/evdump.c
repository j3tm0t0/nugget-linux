/* evdump [DEVICE]: print input events (default /dev/input/event0). */
#include <fcntl.h>
#include <linux/input.h>
#include <stdio.h>
#include <unistd.h>
int main(int argc, char **argv)
{
	struct input_event e;
	int fd = open(argc > 1 ? argv[1] : "/dev/input/event0", O_RDONLY);
	if (fd < 0) { perror("open"); return 1; }
	while (read(fd, &e, sizeof e) == sizeof e)
		if (e.type)
			printf("type %d code %d value %d\n", e.type, e.code, e.value), fflush(stdout);
	return 0;
}
