---
title: Configuration & Tuning
description: Worker and storage settings for the native engine.
---

## Worker and storage settings

`lamina.query_workers` accepts 0–256. Zero selects parallelism automatically. The persistent Rayon pool is sized from available CPUs, capped at 32 threads. Parquet ingestion caps explicit worker counts at 32 and its automatic selection at 16.

The Parquet importer chooses the storage format and compression for each column automatically. It ignores `lamina.storage_compression` and `lamina.storage_format`. Inspect effective settings after loading the extension library in the session.

```sql
SELECT name, setting FROM pg_settings WHERE name LIKE 'lamina.%';
```

Add `pg_lamina` to the existing `shared_preload_libraries` list and restart PostgreSQL to enable the persistent worker.
