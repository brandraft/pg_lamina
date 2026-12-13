---
title: ClickBench Benchmarks
description: Format v2 cold and hot ClickBench totals on AWS, with a separate historical ARM64 study.
---

## Format v2 · AWS c6a.4xlarge

The project reports 43 ClickBench queries over 99,997,497 rows on 16 vCPU and 32 GiB of memory, with untuned settings. Times are totals across the query set.

| Engine | Cold | Hot | Data size |
| --- | ---: | ---: | ---: |
| pg_lamina v0.4.0 | 57.58 s | 10.51 s | 11.55 GB |
| ClickHouse | 81.55 s | 8.96 s | 9.04 GB |
| pg_clickhouse | 76.43 s | 15.20 s | 9.04 GB |
| DuckDB | 82.89 s | 24.88 s | 14.37 GB |

## Earlier ARM64 study

Evaluated on the full **99,997,497-row, 105-column** ClickBench dataset on a **4-CPU Oracle ARM64** worker (five shuffled passes per engine, PostgreSQL 17.11, all 43 query results independently verified):

### Summary Results

| Engine | Sum of 43 Warm Medians | Wins vs. ClickHouse | Wins vs. TimescaleDB | Median Ratio vs. ClickHouse | Storage Size |
| --- | ---: | ---: | ---: | ---: | ---: |
| **pg_lamina** | **41.17 s** | **27 / 43** | **43 / 43** | **0.422×** | 13.43 GB (763 segments) |
| ClickHouse | 90.42 s | — | — | 1.000× | 9.73 GB |
| TimescaleDB 2.31.0 (compressed) | 3,609.52 s | — | — | — | 73 compressed chunks |

### Methodology & First-Pass Behavior

- Both `pg_lamina` and ClickHouse sorted on `(searchphrase, mobilephonemodel)`, with `pg_lamina` using conversion-time summaries configured in the published profile.
- On the **first shuffled pass** (OS page cache not reset), all 43 queries summed to **86.96 s** in `pg_lamina` and **95.87 s** in ClickHouse (median individual query ratio `1.64×`).
- Sorted heap conversion took **143 minutes** after heap and index preparation.

### Reproduction Artifacts

All benchmark definitions, trial logs, and CloudNativePG switchover verifications are checked into the repository:

- [Runnable ClickBench profile](https://github.com/justusepostgres/pg_lamina/blob/main/benchmarks/clickbench/profiles/README.md)
- [Paired assessment JSON](https://github.com/justusepostgres/pg_lamina/blob/main/benchmarks/research/q10-pair-runs-paired-three-engine-assessment-v1.json)
- [Full 3-engine trial data (`phrase-model-wide-43-oracle-100m-v1.json.gz`)](https://github.com/justusepostgres/pg_lamina/blob/main/benchmarks/research/phrase-model-wide-43-oracle-100m-v1.json.gz)
- [CNPG switchover verification](https://github.com/justusepostgres/pg_lamina/blob/main/benchmarks/cnpg/q10-pair-runs-switchover-v1.json)
