\set ON_ERROR_STOP on

CREATE EXTENSION pg_lamina;

CREATE TABLE public.orders_heap (
    id bigint,
    region text,
    code varchar(16),
    flag boolean,
    qty smallint,
    bucket integer,
    amount double precision,
    order_date date,
    created_at timestamp
);

INSERT INTO public.orders_heap VALUES
    (1, 'west',  'A1', true,  2, 10, 25.5, '2026-01-01', '2026-01-01 10:00:00'),
    (2, 'east',  'B2', false, 5, 20, 40.0, '2026-01-02', '2026-01-02 11:30:00'),
    (3, 'west',  'C3', true,  1, 10, 15.0, '2026-01-03', '2026-01-03 09:15:00'),
    (4, 'north', NULL, NULL,  3, 30, NULL, '2026-01-04', '2026-01-04 08:00:00');

-- 1. Transactional rollback must discard conversion, delta table, and triggers
BEGIN;
SELECT lamina.convert_table('public.orders_heap', 'rolled_back_orders');
DO $$ BEGIN
    ASSERT (SELECT q->>'n' FROM lamina.query('SELECT count(*) AS n FROM rolled_back_orders') q) = '4',
        'uncommitted convert_table count mismatch';
END $$;
ROLLBACK;

DO $$ BEGIN
    ASSERT NOT EXISTS (SELECT 1 FROM lamina.tables WHERE name = 'rolled_back_orders'),
        'rolled back table should not exist';
    ASSERT NOT EXISTS (
        SELECT 1 FROM pg_trigger
        WHERE tgrelid = 'public.orders_heap'::regclass AND tgname LIKE '_lamina_%'
    ), 'rolled back triggers should not exist';
END $$;

-- 2. Sorted heap table conversion
SELECT lamina.convert_table_sorted('public.orders_heap', 'orders', ARRAY['region', 'id']);

DO $$ BEGIN
    ASSERT (SELECT row_count FROM lamina.tables WHERE name = 'orders') = 4,
        'lamina.tables.row_count mismatch';
    ASSERT (SELECT q->>'n' FROM lamina.query('SELECT count(*) AS n FROM orders') q) = '4',
        'initial count(*) mismatch';
    ASSERT (SELECT q->>'s' FROM lamina.query('SELECT sum(amount) AS s FROM orders WHERE region = ''west''') q)::double precision = 40.5,
        'initial filtered sum mismatch';
    ASSERT (SELECT pending_inserts FROM lamina.sync_state s JOIN lamina.tables t ON t.id = s.table_id WHERE t.name = 'orders') = 0,
        'initial pending_inserts should be 0';
    ASSERT (SELECT NOT needs_rebuild FROM lamina.sync_state s JOIN lamina.tables t ON t.id = s.table_id WHERE t.name = 'orders'),
        'initial needs_rebuild should be false';
END $$;

-- 3. INSERT into heap table -> incremental delta flush via reconcile_table
INSERT INTO public.orders_heap VALUES
    (5, 'south', 'D4', true,  4, 40, 50.0, '2026-01-05', '2026-01-05 12:00:00'),
    (6, 'west',  'E5', false, 2, 10, 10.0, '2026-01-06', '2026-01-06 14:00:00');

DO $$ BEGIN
    ASSERT (SELECT pending_inserts FROM lamina.sync_state s JOIN lamina.tables t ON t.id = s.table_id WHERE t.name = 'orders') = 2,
        'pending_inserts should be 2 after INSERT';
    ASSERT (SELECT NOT needs_rebuild FROM lamina.sync_state s JOIN lamina.tables t ON t.id = s.table_id WHERE t.name = 'orders'),
        'INSERT alone should not set needs_rebuild';
END $$;

SELECT lamina.reconcile_table('orders');

DO $$ BEGIN
    ASSERT (SELECT q->>'n' FROM lamina.query('SELECT count(*) AS n FROM orders') q) = '6',
        'count(*) after incremental insert flush mismatch';
    ASSERT (SELECT q->>'s' FROM lamina.query('SELECT sum(amount) AS s FROM orders WHERE region = ''west''') q)::double precision = 50.5,
        'sum(amount) after incremental insert flush mismatch';
    ASSERT (SELECT count(*) FROM lamina.parts p JOIN lamina.tables t ON t.id = p.table_id WHERE t.name = 'orders') = 2,
        'incremental flush should have added a 2nd part';
    ASSERT (SELECT pending_inserts FROM lamina.sync_state s JOIN lamina.tables t ON t.id = s.table_id WHERE t.name = 'orders') = 0,
        'pending_inserts should reset to 0 after flush';
END $$;

-- 4. UPDATE on heap table -> needs_rebuild -> atomic part swap via reconcile_table
UPDATE public.orders_heap SET amount = 100.0, region = 'west' WHERE id = 2;

DO $$ BEGIN
    ASSERT (SELECT needs_rebuild FROM lamina.sync_state s JOIN lamina.tables t ON t.id = s.table_id WHERE t.name = 'orders'),
        'UPDATE should set needs_rebuild = true';
END $$;

SELECT lamina.reconcile_table('orders');

DO $$ BEGIN
    ASSERT (SELECT q->>'n' FROM lamina.query('SELECT count(*) AS n FROM orders WHERE region = ''west''') q) = '4',
        'west count after UPDATE reconcile mismatch';
    ASSERT (SELECT q->>'s' FROM lamina.query('SELECT sum(amount) AS s FROM orders WHERE region = ''west''') q)::double precision = 150.5,
        'west sum after UPDATE reconcile mismatch';
    ASSERT (SELECT count(*) FROM lamina.parts p JOIN lamina.tables t ON t.id = p.table_id WHERE t.name = 'orders') = 1,
        'rebuild should produce 1 clean part';
    ASSERT (SELECT min(p.part_id) FROM lamina.parts p JOIN lamina.tables t ON t.id = p.table_id WHERE t.name = 'orders') >= 2,
        'rebuild part_id must be monotonically increasing';
END $$;

-- 5. DELETE on heap table -> reconcile_table
DELETE FROM public.orders_heap WHERE id IN (1, 4);
SELECT lamina.reconcile_table('orders');

DO $$ BEGIN
    ASSERT (SELECT q->>'n' FROM lamina.query('SELECT count(*) AS n FROM orders') q) = '4',
        'count(*) after DELETE reconcile mismatch';
    ASSERT (SELECT q->>'s' FROM lamina.query('SELECT sum(id) AS s FROM orders') q) = '16',
        'sum(id) after DELETE reconcile mismatch';
END $$;

-- 6. append_table + compact_table
CREATE TABLE public.orders_batch (LIKE public.orders_heap);
INSERT INTO public.orders_batch VALUES
    (7, 'east', 'F6', true, 1, 20, 30.0, '2026-01-07', '2026-01-07 15:00:00');
SELECT lamina.append_table('public.orders_batch', 'orders', 'drop');

DO $$ BEGIN
    ASSERT to_regclass('public.orders_batch') IS NULL,
        'append_table with drop should drop staging table';
    ASSERT (SELECT q->>'n' FROM lamina.query('SELECT count(*) AS n FROM orders') q) = '5',
        'count(*) after append_table mismatch';
END $$;

-- compact_table rebuilds from linked heap source (4 rows in orders_heap)
SELECT lamina.compact_table('orders');
DO $$ BEGIN
    ASSERT (SELECT q->>'n' FROM lamina.query('SELECT count(*) AS n FROM orders') q) = '4',
        'count(*) after compact_table mismatch';
END $$;

-- 7. TRUNCATE on heap table -> reconcile_table -> 0 rows
TRUNCATE TABLE public.orders_heap;
SELECT lamina.reconcile_table('orders');

DO $$ BEGIN
    ASSERT (SELECT row_count FROM lamina.tables WHERE name = 'orders') = 0,
        'row_count after TRUNCATE reconcile should be 0';
    ASSERT (SELECT q->>'n' FROM lamina.query('SELECT count(*) AS n FROM orders') q) = '0',
        'count(*) after TRUNCATE reconcile should be 0';
END $$;

-- 8. DELETE FROM lamina.tables -> cleanup trigger removes triggers and delta table
DELETE FROM lamina.tables WHERE name = 'orders';

DO $$ BEGIN
    ASSERT NOT EXISTS (
        SELECT 1 FROM pg_trigger
        WHERE tgrelid = 'public.orders_heap'::regclass AND tgname LIKE '_lamina_%'
    ), 'cleanup trigger should drop source triggers';
    ASSERT NOT EXISTS (
        SELECT 1 FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'lamina' AND c.relname LIKE '_delta_%'
    ), 'cleanup trigger should drop delta table';
END $$;
