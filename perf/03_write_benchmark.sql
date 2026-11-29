\echo 'Run this file before and after applying perf/02_indexes.sql.'
\echo 'The trigger remains enabled; the insert is rolled back, so this measures real write cost'
\echo 'while preserving existing loan and audit data.'
\timing on
BEGIN;

INSERT INTO loan(copy_id, member_id, borrowed_on, due_on, returned_on)
SELECT 1 + floor(random() * 60000)::int,
       1 + floor(random() * 5000)::int,
       borrowed,
       borrowed + 14,
       borrowed + 5
FROM (
    SELECT DATE '2024-01-01'
           + floor(random() * 700)::int AS borrowed
    FROM generate_series(1, 100000)
) s;

ROLLBACK;
\timing off
