---
title: SQL Reference
description: Parquet ingestion, native queries, profiling, and catalog discovery.
---

## Native SQL interface

| Function | Purpose |
| --- | --- |
| `lamina.ingest_parquet(path, destination [, sort_keys, schema_table])` | Read local Parquet input and register Format v2 parts. |
| `lamina.query(sql)` | Execute a supported analytical query and return JSONB rows. |
| `lamina.profile_query(sql)` | Execute and profile a query. |

These functions require a PostgreSQL superuser. The optional schema table provides column definitions for ingestion. The path is resolved by the PostgreSQL server.

`profile_query` executes the query and returns a JSONB object with `engine` (`native_v2`), `elapsed_ms`, `phases_ms.catalog`, `phases_ms.execute`, `row_count`, and `rows`. The row count describes the returned result.

Use `lamina.tables` for table names and row counts and `lamina.parts` for part paths and granule counts. See the [quick start](../quick-start/) for a complete import.

For Format v1, see the [v0.3.0 sql reference guide](https://github.com/justusepostgres/pg_lamina/blob/25a9c66fd50f9a1e87c48d339e4b1e418d6a4fc9/website/src/content/docs/docs/sql-reference.md).
