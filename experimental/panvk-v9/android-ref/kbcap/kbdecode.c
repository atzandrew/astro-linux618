/*
 * kbdecode SUBMIT_PREFIX [GPU_ID]: decode a kbcap dump with Mesa's pandecode.
 *   SUBMIT_PREFIX.mem   : records {u64 gpu_va; u64 size; bytes[size]}
 *   SUBMIT_PREFIX.atoms : lines "jc core_req atom_number"
 * Every mapping is injected with pandecode_inject_mmap, then each atom's job chain is
 * decoded with pandecode_jc (Valhall v9 for GPU_ID 0x90930000, the Mali-G57) and
 * shaders are disassembled with pan_disassemble. Output: pandecode's dump file
 * (PANDECODE_DUMP_FILE, default ./pandecode.dump.N).
 * KBDECODE_EXEC_FILL=1: ARM's driver keeps shader code in the GPU-only exec zone
 * (0x7f00000000) and unmaps the CPU view long before the captured frame, so kbcap never
 * sees it. This injects 256 MiB of zeros there so descriptors still decode (shader
 * disassembly is switched off then).
 * Built on Hydra against the PanVK build tree (see build-kbdecode.sh).
 */
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "wrap.h"

void pan_disassemble(FILE *fp, const void *code, size_t size, uint64_t gpu_id,
                     bool verbose);

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "usage: kbdecode SUBMIT_PREFIX [GPU_ID]\n");
        return 1;
    }
    uint64_t gpu_id = argc > 2 ? strtoull(argv[2], NULL, 0) : 0x90930000ull;
    char path[1024];

    struct pandecode_context *ctx = pandecode_create_context(false);
    bool exec_fill = getenv("KBDECODE_EXEC_FILL") != NULL;
    if (exec_fill) {
        unsigned sz = 256u << 20;
        pandecode_inject_mmap(ctx, 0x7f00000000ull, calloc(1, sz), sz, "exec-zone-zeros");
    } else {
        pandecode_set_disassemble(ctx, pan_disassemble);
    }

    snprintf(path, sizeof path, "%s.mem", argv[1]);
    FILE *f = fopen(path, "rb");
    if (!f) { perror(path); return 1; }
    unsigned nmaps = 0;
    uint64_t hdr[2];
    while (fread(hdr, 8, 2, f) == 2) {
        void *buf = malloc(hdr[1]);
        if (!buf || fread(buf, 1, hdr[1], f) != hdr[1]) { fprintf(stderr, "short read\n"); break; }
        char name[64];
        snprintf(name, sizeof name, "kbcap-%u", nmaps);
        pandecode_inject_mmap(ctx, hdr[0], buf, (unsigned)hdr[1], name);
        nmaps++;   /* buffers stay alive until exit */
    }
    fclose(f);
    fprintf(stderr, "%u mappings injected\n", nmaps);

    snprintf(path, sizeof path, "%s.atoms", argv[1]);
    f = fopen(path, "r");
    if (!f) { perror(path); return 1; }
    unsigned long long jc;
    unsigned core_req, nr;
    unsigned natoms = 0;
    char line[1024];
    while (fgets(line, sizeof line, f) && sscanf(line, "%llx %x %u", &jc, &core_req, &nr) == 3) {
        fprintf(stderr, "atom %u jc 0x%llx core_req 0x%x\n", nr, jc, core_req);
        /* BASE_JD_REQ_SOFT_JOB (0x200): jc is a CPU pointer, no GPU job chain. */
        if (jc && !(core_req & 0x200))
            pandecode_jc(ctx, jc, gpu_id);
        natoms++;
    }
    fclose(f);
    pandecode_next_frame(ctx);
    pandecode_destroy_context(ctx);
    fprintf(stderr, "%u atoms decoded\n", natoms);
    return 0;
}
