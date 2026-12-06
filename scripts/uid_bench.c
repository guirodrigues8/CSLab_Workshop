#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

static inline double now_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec * 1e9 + (double)ts.tv_nsec;
}

static void die(const char *msg) {
    fprintf(stderr, "ERROR %s: %s\n", msg, strerror(errno));
    exit(1);
}

int main(void) {
    const char *target = "/data/bench_target";
    const char *tmpfile = "/data/bench_create";
    unlink(target);
    unlink(tmpfile);

    int fd = open(target, O_CREAT | O_WRONLY | O_TRUNC, 0644);
    if (fd < 0) die("open target");
    close(fd);

    const int N_GETUID = 2000000;
    const int N_STAT   = 500000;
    const int N_CHOWN  = 200000;
    const int N_CREAT  = 50000;

    volatile uid_t sink = 0;
    struct stat st;
    double t0, t1;

    /* 1. getuid() via raw syscall (bypasses any libc caching) */
    t0 = now_ns();
    for (int i = 0; i < N_GETUID; i++) {
        sink += (uid_t)syscall(SYS_getuid);
    }
    t1 = now_ns();
    double ns_getuid = (t1 - t0) / N_GETUID;

    /* 2. stat() on bind-mounted file */
    t0 = now_ns();
    for (int i = 0; i < N_STAT; i++) {
        if (stat(target, &st) != 0) die("stat");
        sink += st.st_uid;
    }
    t1 = now_ns();
    double ns_stat = (t1 - t0) / N_STAT;

    /* 3. chown(0, 0) on container-owned bind-mounted file */
    t0 = now_ns();
    for (int i = 0; i < N_CHOWN; i++) {
        if (chown(target, 0, 0) != 0) die("chown");
    }
    t1 = now_ns();
    double ns_chown = (t1 - t0) / N_CHOWN;

    /* 4. open(O_CREAT|O_EXCL) + close + unlink */
    t0 = now_ns();
    for (int i = 0; i < N_CREAT; i++) {
        int cfd = open(tmpfile, O_CREAT | O_EXCL | O_WRONLY, 0644);
        if (cfd < 0) die("open O_CREAT");
        close(cfd);
        if (unlink(tmpfile) != 0) die("unlink");
    }
    t1 = now_ns();
    double ns_creat = (t1 - t0) / N_CREAT;

    unlink(target);
    if (sink == 123456789) fprintf(stderr, " "); /* prevent dead-code elimination */

    printf("%.2f,%.2f,%.2f,%.2f\n", ns_getuid, ns_stat, ns_chown, ns_creat);
    return 0;
}
