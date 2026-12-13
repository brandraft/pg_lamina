---
title: Quick Start
description: Convert a PostgreSQL heap table or import a Parquet file and query it with pg_lamina.
---

Use PostgreSQL 17, 18, or 19 with pg_lamina installed. Run the extension commands as a PostgreSQL superuser.

## Option 1: Convert a PostgreSQL heap table

Convert an ordinary logged heap table into Format v2 columnar parts. The source heap table is preserved with statement-level triggers that track subsequent writes.

```sql
CREATE EXTENSION IF NOT EXISTS pg_lamina;

CREATE TABLE public.orders_heap (
    id bigint,
    region text,
    amount double precision
);

INSERT INTO public.orders_heap VALUES
    (1, 'west', 25.5),
    (2, 'east', 40.0),
    (3, 'west', 15.0);

SELECT lamina.convert_table_sorted('public.orders_heap', 'orders', ARRAY['region', 'id']);
SELECT * FROM lamina.query('SELECT region, SUM(amount) AS total FROM orders GROUP BY region');
```

With `shared_preload_libraries = 'pg_lamina'`, subsequent `INSERT`, `UPDATE`, `DELETE`, and `TRUNCATE` changes on `public.orders_heap` are reconciled automatically by the background worker (controlled by `lamina.reconcile_interval_ms`, default `1000` ms). You can also trigger reconciliation immediately:

```sql
INSERT INTO public.orders_heap VALUES (4, 'north', 30.0);
UPDATE public.orders_heap SET amount = 55.0 WHERE id = 2;

SELECT lamina.reconcile_table('orders');
SELECT * FROM lamina.sync_state;
```

## Option 2: Import a Parquet file

The repository includes a four-row sample in `tests/fixtures/events.parquet`. Place it in a directory readable by the PostgreSQL service account and use its absolute server-side path.

```sql
CREATE EXTENSION IF NOT EXISTS pg_lamina;
SELECT lamina.ingest_parquet('/data/events.parquet', 'events');
SELECT * FROM lamina.query('SELECT COUNT(*) AS total FROM events');
```

Inspect the catalog to verify the imported row count:

```sql
SELECT name, row_count
FROM lamina.tables WHERE name = 'events';
```
