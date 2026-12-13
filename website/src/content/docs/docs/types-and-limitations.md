---
title: Supported Types & Limitations
description: Input types and execution limits for columnar storage.
---

## Native engine limits

Heap conversion supports `boolean`, `smallint`, `integer`, `bigint`, `double precision`, `date`, `timestamp without time zone`, `text`, `varchar`, and `char`. The Parquet reader normalizes booleans, integers, floating-point values, dates, timestamps, and text or binary columns into native boolean, signed 16/32/64-bit integer, 64-bit float, Date32, microsecond timestamp, and UTF-8 columns. Unsupported input types produce an import error. Binary input is normalized to text; invalid UTF-8 bytes can become replacement characters. Use a reversible encoding before import if exact binary round trips are required.

Heap conversion requires an ordinary logged heap table (partitioned, inherited, temporary, and unlogged tables are not supported). `INSERT` changes are flushed incrementally into new Format v2 parts, while `UPDATE`, `DELETE`, and `TRUNCATE` trigger an atomic part rebuild on the next background reconciliation tick (or immediately via `lamina.reconcile_table`).

The native planner accepts supported single-table analytical queries. Joins across analytical tables, `attach_staging_table`, and direct CSV/TSV import (`ingest_csv`/`ingest_tsv`) are not yet supported on Format v2. Use `lamina.convert_table` / `lamina.convert_table_sorted` for heap tables or `lamina.ingest_parquet` for Parquet files.
