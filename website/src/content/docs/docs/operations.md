---
title: Operations & Development
description: Version checks, native part files, and recovery planning.
---

## Native part files

Check the installed release before choosing an upgrade or recovery procedure.

```sql
SELECT extversion FROM pg_extension WHERE extname = 'pg_lamina';
```

Format v2 stores part directories beneath `$PGDATA/pg_lamina/`. The catalog records relative paths in `lamina.parts`. A logical dump of the catalog alone cannot restore the column data. Retain source Parquet files for re-ingestion or verify a backup that captures part files and the matching database state together.

The v0.4.0 query engine resolves tables with `format_version = 2`. Re-ingest source data into new v2 tables and validate query results when migrating from older formats.

## Verify crash recovery

The repository recovery test checks that an immediate PostgreSQL restart preserves a committed four-row native table and hides the catalog entry for an uncommitted import. This exercises a restart on the same data directory. Restoring catalog rows on a different host also requires the corresponding native files.

Run the following only against the repository’s disposable local cluster. The test script recreates its test database.

```sh
bash scripts/dev-cluster.sh start
bash scripts/test.sh
bash scripts/recovery-test.sh
bash scripts/dev-cluster.sh stop
```

For Format v1, see the [v0.3.0 operations guide](https://github.com/justusepostgres/pg_lamina/blob/25a9c66fd50f9a1e87c48d339e4b1e418d6a4fc9/website/src/content/docs/docs/operations.md).
