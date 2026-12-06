/*
 * pfcnt SECONDS [INTERVAL_MS] [DELAY_S]: raw Mali hardware counters through panfrost's
 * (unstable) perfcnt ioctls, for the Linux side of the Android comparison.
 *
 * Needs `echo Y > /sys/module/panfrost/parameters/unstable_ioctls` (root). Waits DELAY_S
 * (default 0), then dumps every INTERVAL_MS (default 200) for SECONDS and adds each
 * dump to 64-bit sums (a dump returns the counts since the previous one: the hardware
 * clears on PRFCNT_SAMPLE; `pfcnt` checks this by printing the first two dumps' GPU
 * cycle counts to stderr). Counters are GPU-wide (all clients).
 *
 * Dump layout (panfrost_perfcnt.c, non-v4): blocks of 64 x u32: job manager, tiler,
 * L2 x nl2c, shader core x fls(shader_present). Output CSV on stdout:
 *   block,index,counter,sum      block = fe|tiler|memory|core, index = block instance
 * Counter numbers are hardware indices; make-g57-map.py maps them with HWCPipe's
 * Mali-G57 table.
 * PFCNT_SERIES=file: also writes one line per dump, "t_mono_s gpu_active frag_queue
 * nonfrag_queue" (fe counters 6, 10, 18: cycles in that dump), to line the counters up
 * with a trace-cmd -C mono capture.
 */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>
#include <drm/drm.h>

struct drm_panfrost_get_param { uint32_t param; uint32_t pad; uint64_t value; };
struct drm_panfrost_perfcnt_enable { uint32_t enable; uint32_t counterset; };
struct drm_panfrost_perfcnt_dump { uint64_t buf_ptr; uint32_t state; uint32_t pad; };
#define DRM_PANFROST_GET_PARAM 0x04
#define DRM_PANFROST_PERFCNT_ENABLE 0x06
#define DRM_PANFROST_PERFCNT_DUMP 0x07
#define IOCTL_GET_PARAM DRM_IOWR(DRM_COMMAND_BASE + DRM_PANFROST_GET_PARAM, struct drm_panfrost_get_param)
#define IOCTL_PERFCNT_ENABLE DRM_IOW(DRM_COMMAND_BASE + DRM_PANFROST_PERFCNT_ENABLE, struct drm_panfrost_perfcnt_enable)
#define IOCTL_PERFCNT_DUMP DRM_IOWR(DRM_COMMAND_BASE + DRM_PANFROST_PERFCNT_DUMP, struct drm_panfrost_perfcnt_dump)
#define PARAM_SHADER_PRESENT 2
#define PARAM_MEM_FEATURES 11

static int open_panfrost(void)
{
    char path[64], name[32];
    for (int i = 128; i < 136; i++) {
        snprintf(path, sizeof path, "/dev/dri/renderD%d", i);
        int fd = open(path, O_RDWR | O_CLOEXEC);
        if (fd < 0)
            continue;
        struct drm_version v = {0};
        v.name = name; v.name_len = sizeof name - 1;
        memset(name, 0, sizeof name);
        if (ioctl(fd, DRM_IOCTL_VERSION, &v) == 0 && strcmp(name, "panfrost") == 0)
            return fd;
        close(fd);
    }
    return -1;
}

static uint64_t param(int fd, uint32_t p)
{
    struct drm_panfrost_get_param g = { .param = p };
    if (ioctl(fd, IOCTL_GET_PARAM, &g)) { perror("GET_PARAM"); exit(1); }
    return g.value;
}

int main(int argc, char **argv)
{
    double secs = argc > 1 ? atof(argv[1]) : 1.0;
    unsigned interval = argc > 2 ? atoi(argv[2]) : 200;
    double delay = argc > 3 ? atof(argv[3]) : 0.0;
    int fd = open_panfrost();
    if (fd < 0) { fprintf(stderr, "no panfrost render node\n"); return 1; }
    uint64_t sp = param(fd, PARAM_SHADER_PRESENT), mf = param(fd, PARAM_MEM_FEATURES);
    unsigned nl2c = ((mf >> 8) & 0xf) + 1, ncores = 64 - __builtin_clzll(sp);
    unsigned nblocks = 2 + nl2c + ncores;
    size_t words = (size_t)nblocks * 64;
    uint32_t *buf = calloc(words, 4);
    uint64_t *sum = calloc(words, 8);

    struct drm_panfrost_perfcnt_enable en = { .enable = 1, .counterset = 0 };
    if (ioctl(fd, IOCTL_PERFCNT_ENABLE, &en)) {
        perror("PERFCNT_ENABLE (unstable_ioctls=Y?)");
        return 1;
    }
    struct drm_panfrost_perfcnt_dump d = { .buf_ptr = (uintptr_t)buf };
    if (delay > 0)
        usleep((useconds_t)(delay * 1e6));
    ioctl(fd, IOCTL_PERFCNT_DUMP, &d);  /* discard: counts before the window */

    const char *series = getenv("PFCNT_SERIES");
    FILE *sf = series ? fopen(series, "w") : NULL;
    struct timespec t0, t;
    clock_gettime(CLOCK_MONOTONIC, &t0);
    unsigned n = 0;
    for (;;) {
        usleep(interval * 1000);
        if (ioctl(fd, IOCTL_PERFCNT_DUMP, &d)) { perror("PERFCNT_DUMP"); break; }
        if (n < 2)  /* fe counter 6 = GPU active cycles: small and similar if cleared */
            fprintf(stderr, "dump %u: fe[6] = %u\n", n, buf[6]);
        for (size_t i = 0; i < words; i++)
            sum[i] += buf[i];
        n++;
        clock_gettime(CLOCK_MONOTONIC, &t);
        if (sf)
            fprintf(sf, "%ld.%09ld %u %u %u\n", (long)t.tv_sec, t.tv_nsec, buf[6], buf[10], buf[18]);
        if ((t.tv_sec - t0.tv_sec) + (t.tv_nsec - t0.tv_nsec) / 1e9 >= secs)
            break;
    }
    double el = (t.tv_sec - t0.tv_sec) + (t.tv_nsec - t0.tv_nsec) / 1e9;
    if (sf)
        fclose(sf);
    en.enable = 0;
    ioctl(fd, IOCTL_PERFCNT_ENABLE, &en);

    printf("# seconds=%.3f dumps=%u shader_present=0x%llx nl2c=%u ncores=%u\n", el, n,
           (unsigned long long)sp, nl2c, ncores);
    printf("block,index,counter,sum\n");
    for (unsigned b = 0; b < nblocks; b++) {
        const char *type; unsigned idx;
        if (b == 0) { type = "fe"; idx = 0; }
        else if (b == 1) { type = "tiler"; idx = 0; }
        else if (b < 2 + nl2c) { type = "memory"; idx = b - 2; }
        else { idx = b - 2 - nl2c; if (!(sp & (1ull << idx))) continue; type = "core"; }
        for (unsigned c = 4; c < 64; c++)  /* 0-3: block header */
            if (sum[b * 64 + c])
                printf("%s,%u,%u,%llu\n", type, idx, c, (unsigned long long)sum[b * 64 + c]);
    }
    return 0;
}
