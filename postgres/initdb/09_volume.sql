-- 09_volume.sql: realistic volume for Component C.
-- This file runs only on an empty PostgreSQL volume, before 10_seed.sql.

ALTER TABLE loan DISABLE TRIGGER trg_loan_after_change;

-- Lookups
INSERT INTO category(name)
SELECT 'Category ' || g
FROM generate_series(1, 50) g
ON CONFLICT (name) DO NOTHING;

INSERT INTO branch(name, address, phone)
SELECT 'Branch ' || g,
       ROW(g || ' Rue Principale',
           'City ' || g,
           (25000 + g)::text,
           'Wilaya ' || (g % 48 + 1))::address_t,
       '031-' || lpad(g::text, 6, '0')
FROM generate_series(1, 10) g
ON CONFLICT (name) DO NOTHING;

-- 5,000 authors
INSERT INTO author(full_name, born_year)
SELECT 'Author ' || g,
       1900 + floor(random() * 100)::int
FROM generate_series(1, 5000) g;

-- 50,000 titles. The 999 + 10-digit form is always 13 digits.
WITH pool AS (
    SELECT ARRAY[
        'sql','databases','history','fiction','science','math','poetry','art','music','law',
        'medicine','physics','chemistry','biology','novel','children','cooking','travel','religion',
        'philosophy','economics','politics','computing','algorithms','networks','security','ai',
        'statistics','geography','sport','theatre','education','psychology','sociology',
        'engineering','architecture','algeria','maghreb','islam','classics'
    ] AS words
)
INSERT INTO title(isbn, name, published_year, pages, language, category_id, keywords)
SELECT '999' || lpad(g::text, 10, '0'),
       'Book ' || g,
       1950 + floor(random() * 75)::int,
       100 + floor(random() * 700)::int,
       (ARRAY['en','fr','ar'])[1 + floor(random() * 3)::int],
       1 + floor(random() * 50)::int,
       ARRAY[
           words[1 + floor(random() * 40)::int],
           words[1 + floor(random() * 40)::int],
           words[1 + floor(random() * 40)::int]
       ]
FROM generate_series(1, 50000) g
CROSS JOIN pool;

-- About 65,000 title-author links.
INSERT INTO title_author(title_id, author_id)
SELECT title_id, 1 + floor(random() * 5000)::int
FROM title
ON CONFLICT DO NOTHING;

INSERT INTO title_author(title_id, author_id)
SELECT title_id, 1 + floor(random() * 5000)::int
FROM title
WHERE title_id % 3 = 0
ON CONFLICT DO NOTHING;

-- 5,000 members
INSERT INTO member(card_no, full_name, email, address, phones)
SELECT 'M' || lpad(g::text, 6, '0'),
       'Member ' || g,
       'member' || g || '@example.com',
       ROW(g || ' Rue des Freres',
           'City ' || (g % 10 + 1),
           '25000',
           'Constantine')::address_t,
       ARRAY['055' || lpad(g::text, 7, '0')]
FROM generate_series(1, 5000) g;

-- 60,000 copies
INSERT INTO copy(title_id, branch_id, barcode)
SELECT 1 + floor(random() * 50000)::int,
       1 + floor(random() * 10)::int,
       'BC' || lpad(g::text, 7, '0')
FROM generate_series(1, 60000) g;

-- 500,000 returned loans over roughly two years.
INSERT INTO loan(copy_id, member_id, borrowed_on, due_on, returned_on)
SELECT copy_id,
       member_id,
       borrowed,
       borrowed + 14,
       borrowed + (1 + floor(random() * 20))::int
FROM (
    SELECT 1 + floor(random() * 60000)::int AS copy_id,
           1 + floor(random() * 5000)::int AS member_id,
           DATE '2024-01-01'
             + floor(random() * 700)::int AS borrowed
    FROM generate_series(1, 500000)
) s;

-- 2,000 open loans on distinct copies.
INSERT INTO loan(copy_id, member_id, borrowed_on, due_on, returned_on)
SELECT copy_id,
       1 + floor(random() * 5000)::int,
       borrowed,
       borrowed + 14,
       NULL
FROM (
    SELECT c.copy_id,
           current_date - floor(random() * 40)::int AS borrowed
    FROM copy c
    WHERE NOT EXISTS (
        SELECT 1
        FROM loan l
        WHERE l.copy_id = c.copy_id
          AND l.returned_on IS NULL
    )
    ORDER BY c.copy_id
    LIMIT 2000
) s;

-- The trigger was disabled for the bulk load, so restore copy status explicitly.
UPDATE copy
SET status = 'on_loan'
WHERE status = 'available'
  AND copy_id IN (
      SELECT copy_id
      FROM loan
      WHERE returned_on IS NULL
  );

-- Add fines for late returns.
INSERT INTO fine(loan_id, amount, issued_on, paid_on)
SELECT loan_id,
       LEAST((returned_on - due_on) * 10, 1000),
       returned_on,
       CASE
           WHEN random() < 0.9 THEN returned_on + 3
           ELSE NULL
       END
FROM loan
WHERE returned_on > due_on
ON CONFLICT (loan_id) DO NOTHING;

ALTER TABLE loan ENABLE TRIGGER trg_loan_after_change;

-- Make the volume visible to the planner and refresh the existing report view.
VACUUM ANALYZE loan;
ANALYZE title;
ANALYZE copy;
ANALYZE member;
REFRESH MATERIALIZED VIEW mv_branch_monthly_stats;
