/*
 * kbcap: LD_PRELOAD capture of the Arm kbase (JM) userspace driver's GPU work.
 *
 * Loaded into a debuggable app with `setprop wrap.<pkg> LD_PRELOAD=...`. Tracks every
 * mmap of /dev/mali0 (on 64-bit kbase, SAME_VA memory has GPU VA == CPU VA) and every
 * KBASE_IOCTL_JOB_SUBMIT. At submits number KBCAP_FIRST .. KBCAP_FIRST+KBCAP_COUNT-1
 * it writes, before the real ioctl:
 *   <dir>/submit-NNNN.atoms : per atom "jc core_req atom_number # stride N raw <hex>"
 *   <dir>/submit-NNNN.mem   : every tracked CPU-readable mapping, as records
 *                             {u64 gpu_va; u64 size; bytes[size]}
 * Decoded offline with Mesa's pandecode (kbdecode.c). Settings: system property
 * debug.kbcap = "FIRST COUNT MAXMB" (defaults 600 2 512; the wrap property value is
 * limited to 92 bytes, so only LD_PRELOAD goes there). Output dir:
 * /data/data/<package from /proc/self/cmdline>/files/kbcap.
 * Android reference work, 2026-12-05.
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#include <android/log.h>
#include <sys/system_properties.h>

#define TAG "kbcap"
#define LOG(...) __android_log_print(ANDROID_LOG_INFO, TAG, __VA_ARGS__)

/* KBASE_IOCTL_TYPE 0x80; JOB_SUBMIT = _IOW(0x80, 2, struct {u64 addr; u32 nr; u32 stride}) */
struct kbase_ioctl_job_submit { uint64_t addr; uint32_t nr_atoms; uint32_t stride; };
#define KBASE_IOCTL_JOB_SUBMIT _IOW(0x80, 2, struct kbase_ioctl_job_submit)

#define MAX_MAPS 65536
static struct { uintptr_t va; uint64_t gpu_va; size_t len; } maps[MAX_MAPS];
static int nmaps;
static unsigned submits;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

static int (*real_ioctl)(int, int, ...);
static void *(*real_mmap)(void *, size_t, int, int, int, off_t);
static int (*real_munmap)(void *, size_t);

static void init_real(void) {
    if (!real_ioctl) {
        real_ioctl = dlsym(RTLD_NEXT, "ioctl");
        real_mmap = dlsym(RTLD_NEXT, "mmap");
        real_munmap = dlsym(RTLD_NEXT, "munmap");
    }
}

/* fd -> 1 mali, 2 not mali, 0 unknown (cached). */
static unsigned char fdkind[4096];
static int is_mali_fd(int fd) {
    if (fd < 0 || fd >= 4096) return 0;
    if (!fdkind[fd]) {
        char p[64], t[256];
        snprintf(p, sizeof p, "/proc/self/fd/%d", fd);
        ssize_t n = readlink(p, t, sizeof t - 1);
        t[n > 0 ? n : 0] = 0;
        fdkind[fd] = strstr(t, "/dev/mali") ? 1 : 2;
        if (fdkind[fd] == 1) LOG("mali fd %d", fd);
    }
    return fdkind[fd] == 1;
}

/* kbase: SAME_VA allocations are mapped through cookie offsets, BASE_MEM_COOKIE_BASE
 * = page 64 (byte offset 0x40000) .. +64 pages (seen on this r26 kbase: 0x41000...),
 * and land at CPU VA == GPU VA; other offsets are the GPU VA itself. Offset 3 << 12
 * is the tracking handle. */
#define COOKIE_LO (64ull << 12)
#define COOKIE_HI (COOKIE_LO + (64ull << 12))
static void track(void *p, size_t len, int prot, int fd, off_t off) {
    if (p == MAP_FAILED || !(prot & PROT_READ) || !is_mali_fd(fd)) return;
    if ((uint64_t)off == (3u << 12)) return;
    uint64_t o = (uint64_t)off;
    uint64_t gva = (o >= COOKIE_LO && o < COOKIE_HI) || o == 0 ? (uint64_t)(uintptr_t)p : o;
    pthread_mutex_lock(&lock);
    if (nmaps < MAX_MAPS) { maps[nmaps].va = (uintptr_t)p; maps[nmaps].gpu_va = gva; maps[nmaps].len = len; nmaps++; }
    pthread_mutex_unlock(&lock);
}

void *mmap(void *addr, size_t len, int prot, int flags, int fd, off_t off) {
    init_real();
    void *p = real_mmap(addr, len, prot, flags, fd, off);
    track(p, len, prot, fd, off);
    return p;
}

void *mmap64(void *addr, size_t len, int prot, int flags, int fd, off64_t off) {
    init_real();
    void *p = real_mmap(addr, len, prot, flags, fd, off);
    track(p, len, prot, fd, off);
    return p;
}

int munmap(void *addr, size_t len) {
    init_real();
    pthread_mutex_lock(&lock);
    for (int i = 0; i < nmaps; i++)
        if (maps[i].va == (uintptr_t)addr) { maps[i] = maps[--nmaps]; break; }
    pthread_mutex_unlock(&lock);
    return real_munmap(addr, len);
}

static char out_dir[256];
static unsigned cfg_first = 600, cfg_count = 2;
static long cfg_maxmb = 512;
/* Resolved at the first dump: at constructor time the process is still named
 * app_process64; Android renames it to the package later. */
static const char *outdir(void) {
    if (!out_dir[0]) {
        char pkg[200] = "";
        FILE *f = fopen("/proc/self/cmdline", "r");
        if (f) { if (!fgets(pkg, sizeof pkg, f)) pkg[0] = 0; fclose(f); }
        char *c = strchr(pkg, ':'); if (c) *c = 0;          /* strip :process suffix */
        snprintf(out_dir, sizeof out_dir, "/data/data/%s/files/kbcap", pkg[0] ? pkg : "unknown");
        mkdir(out_dir, 0700);
    }
    return out_dir;
}

static void load_config(void) {
    char v[PROP_VALUE_MAX] = "";
    if (__system_property_get("debug.kbcap", v) > 0)
        sscanf(v, "%u %u %ld", &cfg_first, &cfg_count, &cfg_maxmb);
}

static void dump(unsigned n, const struct kbase_ioctl_job_submit *js) {
    char path[512];
    snprintf(path, sizeof path, "%s/submit-%04u.atoms", outdir(), n);
    FILE *f = fopen(path, "w");
    if (!f) { LOG("cannot write %s: %s", path, strerror(errno)); return; }
    for (uint32_t i = 0; i < js->nr_atoms; i++) {
        const uint8_t *a = (const uint8_t *)(uintptr_t)js->addr + (size_t)i * js->stride;
        uint64_t jc = 0; uint32_t core_req = 0; uint8_t atom_nr = 0;
        if (js->stride >= 64) {
            /* base_jd_atom (UAPI 11.20+): seq_nr@0 jc@8 udata@16 extres_list@32
             * nr_extres@40 jit_id@42 pre_dep@44 atom_number@48 prio@49 device_nr@50
             * jobslot@51 core_req@52 renderpass_id@56 */
            memcpy(&jc, a + 8, 8); memcpy(&core_req, a + 52, 4); atom_nr = a[48];
        } else {
            /* base_jd_atom_v2: jc@0 ... atom_number@40 core_req@44 */
            memcpy(&jc, a, 8);
            if (js->stride >= 48) memcpy(&core_req, a + 44, 4);
            if (js->stride > 40) atom_nr = a[40];
        }
        fprintf(f, "0x%016llx 0x%08x %u", (unsigned long long)jc, core_req, atom_nr);
        fprintf(f, " # stride %u raw", js->stride);
        for (uint32_t b = 0; b < js->stride && b < 96; b++) fprintf(f, "%s%02x", b % 8 ? "" : " ", a[b]);
        fprintf(f, "\n");
    }
    fclose(f);

    long maxmb = cfg_maxmb;
    snprintf(path, sizeof path, "%s/submit-%04u.mem", outdir(), n);
    f = fopen(path, "wb");
    if (!f) return;
    size_t total = 0;
    pthread_mutex_lock(&lock);
    for (int i = 0; i < nmaps; i++) {
        uint64_t gva = maps[i].gpu_va, sz = maps[i].len;
        if (total + sz > (size_t)maxmb << 20) continue;
        fwrite(&gva, 8, 1, f); fwrite(&sz, 8, 1, f);
        fwrite((void *)maps[i].va, 1, sz, f);
        total += sz;
    }
    pthread_mutex_unlock(&lock);
    fclose(f);
    LOG("submit %u: %u atoms, %d maps, %zu MB", n, js->nr_atoms, nmaps, total >> 20);
}

int ioctl(int fd, int req, ...) {
    init_real();
    va_list ap; va_start(ap, req);
    void *arg = va_arg(ap, void *);
    va_end(ap);
    if ((unsigned)req == (unsigned)KBASE_IOCTL_JOB_SUBMIT && is_mali_fd(fd)) {
        unsigned first = cfg_first, count = cfg_count;
        unsigned n = __atomic_fetch_add(&submits, 1, __ATOMIC_RELAXED);
        if (n >= first && n < first + count)
            dump(n, arg);
    }
    return real_ioctl(fd, req, arg);
}

__attribute__((constructor)) static void kbcap_init(void) {
    init_real();
    load_config();
    LOG("kbcap loaded, submits %u..%u", cfg_first, cfg_first + cfg_count - 1);
}
