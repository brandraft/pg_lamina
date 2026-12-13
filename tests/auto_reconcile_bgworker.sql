\set ON_ERROR_STOP on

CREATE EXTENSION pg_lamina;

CREATE TABLE public.live_metrics (
    id bigint,
    service text,
    latency_ms double precision
);

INSERT INTO public.live_metrics VALUES
    (1, 'api', 12.5),
    (2, 'auth', 8.0);

SELECT lamina.convert_table_sorted('public.live_metrics', 'metrics', ARRAY['service', 'id']);

-- Helper: poll lamina.query until a condition holds (up to 5s)
CREATE FUNCTION public._wait_for_count(expected text) RETURNS void AS $$
DECLARE
    i int;
    got text;
BEGIN
    FOR i IN 1..50 LOOP
        SELECT q->>'n' INTO got FROM lamina.query('SELECT count(*) AS n FROM metrics') q;
        IF got = expected THEN
            RETURN;
        END IF;
        PERFORM pg_sleep(0.1);
    END LOOP;
    RAISE EXCEPTION 'timed out waiting for metrics count = %, last got = %', expected, got;
END;
$$ LANGUAGE plpgsql;

CREATE FUNCTION public._wait_for_sum(expected double precision) RETURNS void AS $$
DECLARE
    i int;
    got double precision;
BEGIN
    FOR i IN 1..50 LOOP
        SELECT (q->>'s')::double precision INTO got
        FROM lamina.query('SELECT sum(latency_ms) AS s FROM metrics') q;
        IF got IS NOT DISTINCT FROM expected THEN
            RETURN;
        END IF;
        PERFORM pg_sleep(0.1);
    END LOOP;
    RAISE EXCEPTION 'timed out waiting for metrics sum = %, last got = %', expected, got;
END;
$$ LANGUAGE plpgsql;

-- 1. INSERT into heap table (committed in its own statement) -> auto-reconcile via bgworker
INSERT INTO public.live_metrics VALUES
    (3, 'api', 20.0),
    (4, 'billing', 15.5);

SELECT public._wait_for_count('4');
SELECT public._wait_for_sum(56.0);

-- 2. UPDATE on heap table -> auto-reconcile rebuild via bgworker
UPDATE public.live_metrics SET latency_ms = 100.0 WHERE id = 1;

SELECT public._wait_for_sum(143.5);

-- 3. DELETE on heap table -> auto-reconcile rebuild via bgworker
DELETE FROM public.live_metrics WHERE id = 2;

SELECT public._wait_for_count('3');
SELECT public._wait_for_sum(135.5);

-- Verify sync_state is clean after auto-reconcile
DO $$ BEGIN
    ASSERT (SELECT pending_inserts = 0 AND NOT needs_rebuild AND last_error IS NULL
            FROM lamina.sync_state s
            JOIN lamina.tables t ON t.id = s.table_id
            WHERE t.name = 'metrics'),
        'sync_state should be clean after background auto-reconcile';
END $$;
