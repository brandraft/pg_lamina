---
title: Supported Types & Limitations
description: Input types and execution limits for native Format v2 parts.
---

## Native engine limits

The Parquet reader normalizes booleans, integers, floating-point values, dates, timestamps, and text or binary columns. Native column representations are boolean, signed 16/32/64-bit integers, 64-bit float, Date32, microsecond timestamp, and UTF-8. Unsupported input types produce an import error. Binary input is normalized to text; invalid UTF-8 bytes can become replacement characters. Use a reversible encoding before import if exact binary round trips are required.

The native planner accepts supported single-table analytical queries. Joins across analytical tables, heap conversion, automatic staging-table ingestion, append, compaction, and direct CSV/TSV import are unavailable in v0.4.0. Prepare Parquet input and call `lamina.ingest_parquet`.

For Format v1, see the [v0.3.0 types and limitations guide](https://github.com/justusepostgres/pg_lamina/blob/25a9c66fd50f9a1e87c48d339e4b1e418d6a4fc9/website/src/content/docs/docs/types-and-limitations.md).
