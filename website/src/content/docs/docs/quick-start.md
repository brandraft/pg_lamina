---
title: Quick Start
description: Import a Parquet file and query it with pg_lamina.
---

Use PostgreSQL 17, 18, or 19 with pg_lamina installed. Run the extension commands as a PostgreSQL superuser.

## Prepare a file

The repository includes a four-row sample in `tests/fixtures/events.parquet`. Place it in a directory readable by the PostgreSQL service account and use its absolute path in the next command. The same fixture is exercised by the image smoke test and native SQL integration suite.

## Import the columns

In PostgreSQL, replace the example path with the absolute server-side path to your file. Use a new destination name for each import.

```sql
CREATE EXTENSION IF NOT EXISTS pg_lamina;
SELECT lamina.ingest_parquet('/data/events.parquet', 'events');
```

## Query the result

```sql
SELECT * FROM lamina.query('SELECT COUNT(*) AS total FROM events');
```

For the sample file, the count is four. Inspect the catalog to verify the imported row count.

```sql
SELECT name, row_count
FROM lamina.tables WHERE name = 'events';
```
