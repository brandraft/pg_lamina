---
title: Overview
description: Native Format v2 columnar analytics inside PostgreSQL.
---

pg_lamina v0.4.0 reads Parquet files into compressed columnar parts. You query those parts from a PostgreSQL connection with the native Rust execution engine.

## How a query runs

1. The backend parses a single-table query and resolves its part paths from `lamina.tables` and `lamina.parts`.
2. When the preloaded background worker is available, the backend dispatches the scan to its worker pool. Otherwise the backend opens the parts and executes locally.
3. The engine reads the columns needed for filtering and aggregation. Results return to the client as JSONB rows.

## Start exploring

- [Load a Parquet file and query it](../quick-start/).
- [Inspect worker and storage settings](../configuration/).
- [Compare ClickBench results](../benchmarks/).
- [Review supported operations](../sql-reference/).
