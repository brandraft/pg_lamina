---
title: Configuration & Tuning
description: Worker and storage settings for the native engine.
---

## Format v2 settings

`lamina.query_workers` accepts 0–256. Zero selects parallelism automatically. The persistent Rayon pool is sized from available CPUs, capped at 32 threads. Parquet ingestion caps explicit worker counts at 32 and its automatic selection at 16.

The extension registers `lamina.storage_compression` and `lamina.storage_format` for compatibility. The native Parquet importer writes Format v2 and chooses column codecs through the writer; changing these settings does not force the output format or codec. Inspect effective settings after loading the extension library in the session.

```sql
SELECT name, setting FROM pg_settings WHERE name LIKE 'lamina.%';
```

Add `pg_lamina` to the existing `shared_preload_libraries` list and restart PostgreSQL to enable the persistent worker.

For Format v1, see the [v0.3.0 configuration guide](https://github.com/justusepostgres/pg_lamina/blob/25a9c66fd50f9a1e87c48d339e4b1e418d6a4fc9/website/src/content/docs/docs/configuration.md).
