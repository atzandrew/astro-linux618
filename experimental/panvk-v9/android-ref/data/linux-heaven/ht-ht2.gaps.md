window 14.991 s, 25336 jobs, GPU busy 96.6% (any job between run and done), idle 0.517 s in 17176 gaps

| fence ctx | client | jobs | run->done total | mean |
|---|---|---|---|---|
| 571 | 106 | 175 | 0.610 s (4.1%) | 3.48 ms |
| 573 | 106 | 350 | 0.362 s (2.4%) | 1.03 ms |
| 961 | None | 41 | 0.044 s (0.3%) | 1.07 ms |
| 961 | 175 | 8809 | 10.941 s (73.0%) | 1.24 ms |
| 963 | None | 80 | 0.004 s (0.0%) | 0.04 ms |
| 963 | 175 | 15881 | 3.920 s (26.2%) | 0.25 ms |

| idle category | time | % of window | gaps |
|---|---|---|---|
| sched turnaround (deps done, job queued) | 0.428 s | 2.9% | 17167 |
| starved (not yet submitted) | 0.088 s | 0.6% | 9 |
| submit latency (ioctl -> run) | 0.001 s | 0.0% | 9 |

| gap length | gaps | idle time |
|---|---|---|
| <50us | 16469 | 272 ms |
| 50-100us | 431 | 28 ms |
| 100-200us | 164 | 24 ms |
| 0.2-0.5ms | 71 | 20 ms |
| 0.5-1ms | 11 | 7 ms |
| 1-2ms | 13 | 18 ms |
| 2-5ms | 11 | 30 ms |
| >5ms | 6 | 118 ms |
