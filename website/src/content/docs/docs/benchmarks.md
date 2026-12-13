---
title: ClickBench Benchmarks
description: Cold and hot query times and storage sizes for 43 ClickBench queries on AWS.
---

## ClickBench on AWS c6a.4xlarge

The project reports 43 ClickBench queries over 99,997,497 rows on 16 vCPU and 32 GiB of memory, with untuned settings. Times are totals across the query set.

| Engine | Cold | Hot | Data size |
| --- | ---: | ---: | ---: |
| pg_lamina v0.4.0 | 57.58 s | 10.51 s | 11.55 GB |
| ClickHouse | 81.55 s | 8.96 s | 9.04 GB |
| pg_clickhouse | 76.43 s | 15.20 s | 9.04 GB |
| DuckDB | 82.89 s | 24.88 s | 14.37 GB |

[Benchmark results and test conditions](https://github.com/justusepostgres/pg_lamina/blob/07cdbe0/README.md)
