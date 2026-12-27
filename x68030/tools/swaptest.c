/* swaptest [KB [PASSES [PROCS]]]: memory filled with a pattern, more than
 * fits, so that it goes to swap and back; each word that's come back wrong
 * is counted (the first few shown). PROCS processes at once. */
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

int main(int argc, char **argv)
{
	unsigned kb = argc > 1 ? atoi(argv[1]) : 1600, passes = argc > 2 ? atoi(argv[2]) : 4;
	int procs = argc > 3 ? atoi(argv[3]) : 1, me = 0, st, bad_any = 0;
	unsigned n = kb * 256, i, p, bad = 0;
	volatile unsigned *m = malloc(n * 4);

	if (!m)
		return 2;
	/* filled before the forks: their pages shared till written */
	for (i = 0; i < n; i++)
		m[i] = i * 2654435761u;
	while (me + 1 < procs && fork() == 0)
		me++;
	for (p = 0; p < passes; p++) {
		for (i = 0; i < n; i++) {
			unsigned want = i * 2654435761u + (p ? p + me * 1000 : 0);

			if (m[i] != want && bad++ < 4)
				printf("proc %d pass %u: word %#x (page %u + %#x): %#x, not %#x\n",
				       me, p, i, i / 1024, i % 1024 * 4, m[i], want);
			m[i] = i * 2654435761u + p + 1 + me * 1000;
		}
		if (!me)
			printf("pass %u: %u wrong\n", p, bad), fflush(stdout);
	}
	while (wait(&st) > 0)
		bad_any |= st;
	printf("swaptest: proc %d: %u wrong of %u words, %u passes\n", me, bad, n, passes);
	return bad || bad_any;
}
