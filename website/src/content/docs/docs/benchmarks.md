---
title: ClickBench Benchmarks
description: Official ClickBench leaderboard results for pg_lamina v0.4.0 (untuned) across AWS x86_64 and ARM64 instances.
---

## Official ClickBench Leaderboard (`v0.4.0`, untuned)

Published on the official [ClickBench Leaderboard](https://benchmark.clickhouse.com/) ([ClickHouse/ClickBench#4150](https://github.com/ClickHouse/ClickBench/pull/4150)) — executed by ClickBench's AWS CI runners over 99,997,497 rows × 105 columns with untuned default settings (**0 nulls, 0 concurrent errors** across 8 AWS instance types).

### `c6a.4xlarge` (16 vCPU, 32 GiB RAM, 165 complete systems)

| Engine | Load | Cold (43q) | Hot (43q) | Data size |
| --- | ---: | ---: | ---: | ---: |
| **pg_lamina v0.4.0** | **119 s** | **62.18 s** (`#12`) | **11.03 s** (`#14`) | 11.55 GB |
| ClickHouse (untuned) | 156 s | 89.26 s | 9.22 s | 9.04 GB |
| pg_clickhouse (untuned) | 147 s | 76.43 s | 15.20 s | 9.04 GB |
| DuckDB (untuned) | 55.6 s | 82.89 s | 24.88 s | 14.37 GB |

### Multi-Machine Scaling vs ClickHouse (Untuned)

| Machine | `pg_lamina` Load | CH Load | `pg_lamina` Cold | CH Cold | `pg_lamina` Hot | Concurrent QPS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **`c6a.4xlarge`** | **119 s** | 156 s | **62.18 s** | 89.26 s | **11.03 s** | 3.76 |
| **`c8g.4xlarge`** *(arm64)* | **99 s** | 149 s | **57.67 s** | 85.27 s | **5.90 s** | 7.38 |
| **`c6a.metal`** | **101 s** | 118 s | **58.18 s** | 76.53 s | **4.26 s** | 12.67 |
| **`c7a.metal-48xl`** | **99 s** | 106 s | **58.05 s** | 74.83 s | **3.37 s** | 15.37 |
| **`c8g.metal-48xl`** *(arm64)* | **90 s** | 106 s | **58.87 s** | 73.64 s | **3.29 s** | 14.67 |

[Live ClickBench Leaderboard](https://benchmark.clickhouse.com/) · [Reproducible ClickBench PR #4150](https://github.com/ClickHouse/ClickBench/pull/4150)
