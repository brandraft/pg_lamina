---
title: Operations & Development
description: Back up columnar data and verify crash recovery.
---

## Native part files

pg_lamina stores part directories beneath `$PGDATA/pg_lamina/`. The catalog records relative paths in `lamina.parts`, and `lamina.sync_state` tracks pending heap inserts, rebuild flags, and reconciliation timestamps. A logical dump of the catalog alone cannot restore the column data: for Parquet-ingested tables, retain source Parquet files or back up `$PGDATA/pg_lamina/` alongside the database; for heap-backed tables, `lamina.compact_table(destination)` can rebuild Format v2 parts directly from the linked heap table.

## Verify crash recovery

The repository recovery test checks that an immediate PostgreSQL restart preserves a committed four-row native table and hides the catalog entry for an uncommitted import. This exercises a restart on the same data directory. Restoring catalog rows on a different host also requires the corresponding native files.

Run the following only against the repository’s disposable local cluster. The test script recreates its test database.

```sh
bash scripts/dev-cluster.sh start
bash scripts/test.sh
bash scripts/recovery-test.sh
bash scripts/dev-cluster.sh stop
```
