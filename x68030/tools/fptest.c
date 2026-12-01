/* Two processes doing floating point at once: each checks its own sums
 * against the same sums done before forking, so FPU state that isn't kept
 * across process switches shows up as a mismatch. */
#include <stdio.h>
#include <unistd.h>
#include <sys/wait.h>

static double sum(double k, int n)
{
	volatile double s = 0;
	for (int i = 1; i <= n; i++)
		s += k / i;
	return s;
}

int main(void)
{
	double want1 = sum(1, 3000), want2 = sum(7, 3000);
	int bad = 0;
	pid_t p = fork();
	for (int r = 0; r < 20; r++)
		if (sum(p ? 1 : 7, 3000) != (p ? want1 : want2))
			bad++;
	if (!p)
		_exit(bad != 0);
	int st;
	waitpid(p, &st, 0);
	printf("fptest: %s (%.6f %.6f)\n", bad || WEXITSTATUS(st) ? "FAIL" : "ok", want1, want2);
	return 0;
}
