window 12.001 s, 20120 jobs, GPU busy 97.1% (any job between run and done), idle 0.353 s in 13685 gaps

| fence ctx | client | jobs | run->done total | mean |
|---|---|---|---|---|
| 1423 | 256 | 138 | 0.523 s (4.4%) | 3.79 ms |
| 1425 | 256 | 276 | 0.273 s (2.3%) | 0.99 ms |
| 1813 | None | 43 | 0.053 s (0.4%) | 1.24 ms |
| 1813 | 325 | 6991 | 8.935 s (74.5%) | 1.28 ms |
| 1815 | None | 84 | 0.015 s (0.1%) | 0.18 ms |
| 1815 | 325 | 12588 | 2.981 s (24.8%) | 0.24 ms |

| idle category | time | % of window | gaps |
|---|---|---|---|
| sched turnaround (deps done, job queued) | 0.345 s | 2.9% | 13684 |
| starved (not yet submitted) | 0.008 s | 0.1% | 1 |
| submit latency (ioctl -> run) | 0.000 s | 0.0% | 1 |

| gap length | gaps | idle time |
|---|---|---|
| <50us | 13210 | 204 ms |
| 50-100us | 248 | 17 ms |
| 100-200us | 129 | 19 ms |
| 0.2-0.5ms | 63 | 19 ms |
| 0.5-1ms | 12 | 8 ms |
| 1-2ms | 16 | 24 ms |
| 2-5ms | 5 | 12 ms |
| >5ms | 2 | 51 ms |
