window 14.972 s, 4519 jobs, GPU busy 12.7% (any job between run and done), idle 13.065 s in 2782 gaps

| fence ctx | client | jobs | run->done total | mean |
|---|---|---|---|---|
| 151 | 32 | 46 | 0.036 s (0.2%) | 0.78 ms |
| 153 | 32 | 92 | 0.006 s (0.0%) | 0.07 ms |
| 541 | 101 | 960 | 1.061 s (7.1%) | 1.11 ms |
| 543 | 101 | 3421 | 1.215 s (8.1%) | 0.36 ms |

| idle category | time | % of window | gaps |
|---|---|---|---|
| starved (not yet submitted) | 12.978 s | 86.7% | 127 |
| sched turnaround (deps done, job queued) | 0.067 s | 0.4% | 2367 |
| dependency pending at g0 | 0.011 s | 0.1% | 288 |
| submit latency (ioctl -> run) | 0.008 s | 0.1% | 127 |

| gap length | gaps | idle time |
|---|---|---|
| <50us | 2266 | 45 ms |
| 50-100us | 357 | 21 ms |
| 100-200us | 29 | 4 ms |
| 0.2-0.5ms | 30 | 9 ms |
| 0.5-1ms | 21 | 14 ms |
| 1-2ms | 15 | 22 ms |
| 2-5ms | 14 | 45 ms |
| >5ms | 50 | 12905 ms |
