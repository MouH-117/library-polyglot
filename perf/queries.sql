\pset pager off
\timing off
\echo '=== Dynamic Q1 member with open loans ==='
SELECT member_id
FROM loan
WHERE returned_on IS NULL
GROUP BY member_id
ORDER BY count(*) DESC
LIMIT 1
\gset

\echo '=== Q1: open loans for member',:member_id,'==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT l.loan_id, t.name AS book, l.borrowed_on, l.due_on
FROM loan l
JOIN copy c ON c.copy_id = l.copy_id
JOIN title t ON t.title_id = c.title_id
WHERE l.member_id = :member_id
  AND l.returned_on IS NULL;

\echo '=== Q2: titles containing the databases keyword ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT title_id, name, published_year
FROM title
WHERE keywords @> ARRAY['databases'];

\echo '=== Q3: loans per branch in June 2024 ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT b.name AS branch, count(*) AS loans
FROM loan l
JOIN copy c ON c.copy_id = l.copy_id
JOIN branch b ON b.branch_id = c.branch_id
WHERE l.borrowed_on BETWEEN DATE '2024-06-01' AND DATE '2024-06-30'
GROUP BY b.name
ORDER BY loans DESC;
