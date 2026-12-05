// hwcsample SECONDS [INTERVAL_MS] [DELAY_S]: sample every Mali hardware counter that
// libGPUCounters (HWCPipe 2.x) knows for GPU 0, for SECONDS after an optional DELAY_S,
// and print one CSV line per counter: name,unit,sum,mean,samples. HWCPipe returns
// most values as float64, raw counts included, so both the sum over samples (right
// for counts: cycles, bytes, pixels) and the mean (right for rates/percentages) are
// printed and the analysis picks per counter. Runs on the device against the Arm
// commercial driver (kbase /dev/mali0). Android reference work, 2026-12-05.
#include <hwcpipe/counter_database.hpp>
#include <hwcpipe/gpu.hpp>
#include <hwcpipe/sampler.hpp>

#include <cstdio>
#include <cstdlib>
#include <string>
#include <unistd.h>
#include <vector>

int main(int argc, char **argv) {
    double seconds = argc > 1 ? atof(argv[1]) : 10.0;
    int interval_ms = argc > 2 ? atoi(argv[2]) : 100;
    double delay = argc > 3 ? atof(argv[3]) : 0.0;

    auto gpu = hwcpipe::gpu(0);
    if (!gpu) {
        fprintf(stderr, "no Mali GPU 0\n");
        return 1;
    }
    fprintf(stderr, "cores %u bus_width %u\n", (unsigned)gpu.num_shader_cores(),
            (unsigned)gpu.bus_width());

    hwcpipe::counter_database db;
    auto config = hwcpipe::sampler_config(gpu);
    struct entry {
        hwcpipe_counter id;
        std::string name, unit;
        double total = 0;
        unsigned n = 0;
        bool is_float = false;
    };
    std::vector<entry> counters;
    for (hwcpipe_counter c : db.counters_for_gpu(gpu)) {
        hwcpipe::counter_metadata meta;
        if (db.describe_counter(c, meta))
            continue;
        if (config.add_counter(c))
            continue;
        counters.push_back({c, meta.name, meta.units ? meta.units : ""});
    }
    fprintf(stderr, "%zu counters enabled\n", counters.size());

    auto sampler = hwcpipe::sampler<>(config);
    if (delay > 0)
        usleep((useconds_t)(delay * 1e6));
    if (auto ec = sampler.start_sampling()) {
        fprintf(stderr, "start_sampling: %s\n", ec.message().c_str());
        return 1;
    }
    int samples = (int)(seconds * 1000 / interval_ms);
    for (int i = 0; i < samples; ++i) {
        usleep(interval_ms * 1000);
        if (auto ec = sampler.sample_now()) {
            fprintf(stderr, "sample_now: %s\n", ec.message().c_str());
            continue;
        }
        for (auto &e : counters) {
            hwcpipe::counter_sample s;
            if (sampler.get_counter_value(e.id, s))
                continue;
            if (s.type == hwcpipe::counter_sample::type::float64) {
                e.is_float = true;
                e.total += s.value.float64;
            } else {
                e.total += (double)s.value.uint64;
            }
            e.n++;
        }
    }
    sampler.stop_sampling();

    printf("name,unit,sum,mean,samples\n");
    for (auto &e : counters)
        printf("\"%s\",%s,%.1f,%.4f,%u\n", e.name.c_str(), e.unit.c_str(), e.total,
               e.n ? e.total / e.n : 0.0, e.n);
    return 0;
}
