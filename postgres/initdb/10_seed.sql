-- ============================================================
-- 10_seed.sql: small hand-written dataset for the demo and report.
-- Runs AFTER 09_volume.sql. Prefixes avoid collisions with volume rows:
--   card_no 'S-', barcode 'SEED-', email '@seed.dz', ISBN '978...' (volume uses '999...').
-- ISBNs / page counts are format-valid illustrative values.
-- ============================================================

INSERT INTO category(name) VALUES
  ('Computer Science'), ('Databases'), ('Algerian Literature'), ('Classic Novels'), ('Children')
ON CONFLICT (name) DO NOTHING;

INSERT INTO branch(name, address, phone, opened_on) VALUES
  ('Central Library Constantine',
   ROW('12 Rue Abane Ramdane', 'Constantine', '25000', 'Constantine')::address_t, '031-000001', DATE '1990-09-01'),
  ('Ali Mendjeli Branch',
   ROW('UV 6, Nouvelle Ville Ali Mendjeli', 'El Khroub', '25100', 'Constantine')::address_t, '031-000002', DATE '2012-03-15'),
  ('Campus Branch',
   ROW('Campus Abdelhamid Mehri', 'Constantine', '25016', 'Constantine')::address_t, '031-000003', DATE '2015-10-01');

INSERT INTO author(full_name, born_year) VALUES
  ('Thomas H. Cormen', 1956), ('C. J. Date', 1941), ('Ramez Elmasri', NULL), ('Shamkant B. Navathe', NULL),
  ('Martin Kleppmann', NULL), ('Kateb Yacine', 1929), ('Mohammed Dib', 1920), ('Assia Djebar', 1936),
  ('Albert Camus', 1913), ('Jane Austen', 1775), ('Harper Lee', 1926), ('Antoine de Saint-Exupery', 1900);

INSERT INTO title(isbn, name, published_year, pages, language, category_id, keywords)
SELECT v.isbn, v.name, v.yr, v.pages, v.lang, c.category_id, v.kw
FROM (VALUES
  ('9780262033848', 'Introduction to Algorithms',              2009, 1312, 'en', 'Computer Science',    ARRAY['algorithms','computing']),
  ('9780321197849', 'An Introduction to Database Systems',     2003, 1024, 'en', 'Databases',           ARRAY['databases','sql']),
  ('9780133970777', 'Fundamentals of Database Systems',        2015, 1272, 'en', 'Databases',           ARRAY['databases','sql','design']),
  ('9781449373320', 'Designing Data-Intensive Applications',   2017,  616, 'en', 'Databases',           ARRAY['databases','distributed','nosql']),
  ('9782020000011', 'Nedjma',                                  1956,  256, 'fr', 'Algerian Literature', ARRAY['novel','algeria']),
  ('9782020000028', 'La Grande Maison',                        1952,  190, 'fr', 'Algerian Literature', ARRAY['novel','algeria']),
  ('9782020000035', 'L''Amour, la fantasia',                   1985,  300, 'fr', 'Algerian Literature', ARRAY['novel','algeria','history']),
  ('9782070360024', 'L''Etranger',                             1942,  186, 'fr', 'Classic Novels',      ARRAY['novel','classics','philosophy']),
  ('9780141439518', 'Pride and Prejudice',                     1813,  480, 'en', 'Classic Novels',      ARRAY['novel','classics']),
  ('9780061120084', 'To Kill a Mockingbird',                   1960,  336, 'en', 'Classic Novels',      ARRAY['novel','classics']),
  ('9782070000043', 'Le Petit Prince',                         1943,   96, 'fr', 'Children',            ARRAY['children','classics'])
) AS v(isbn, name, yr, pages, lang, cat, kw)
JOIN category c ON c.name = v.cat;

INSERT INTO title_author(title_id, author_id)
SELECT t.title_id, a.author_id
FROM (VALUES
  ('9780262033848', 'Thomas H. Cormen'),
  ('9780321197849', 'C. J. Date'),
  ('9780133970777', 'Ramez Elmasri'),
  ('9780133970777', 'Shamkant B. Navathe'),
  ('9781449373320', 'Martin Kleppmann'),
  ('9782020000011', 'Kateb Yacine'),
  ('9782020000028', 'Mohammed Dib'),
  ('9782020000035', 'Assia Djebar'),
  ('9782070360024', 'Albert Camus'),
  ('9780141439518', 'Jane Austen'),
  ('9780061120084', 'Harper Lee'),
  ('9782070000043', 'Antoine de Saint-Exupery')
) AS v(isbn, author)
JOIN title  t ON t.isbn = v.isbn
JOIN author a ON a.full_name = v.author;

-- Every seed title in every seed branch: SEED-001 .. SEED-033.
-- Numbered by ISBN then branch name (not by id), so the mapping is always the same:
--   branches in order: Ali Mendjeli (1), Campus (2), Central Library (3)
--   SEED-001..003 = To Kill a Mockingbird, 004..006 = Fundamentals of DB Systems,
--   010..012 = Introduction to Algorithms, 019..021 = Nedjma, 022..024 = La Grande Maison,
--   028..030 = Le Petit Prince
INSERT INTO copy(title_id, branch_id, barcode, acquired_on)
SELECT t.title_id, b.branch_id,
       'SEED-' || lpad(row_number() OVER (ORDER BY t.isbn, b.name)::text, 3, '0'),
       DATE '2020-01-15'
FROM title t
CROSS JOIN branch b
WHERE t.isbn LIKE '978%'
  AND t.isbn <> '9780000000099'          -- never the demo book
  AND b.name IN ('Central Library Constantine', 'Ali Mendjeli Branch', 'Campus Branch');

INSERT INTO member(card_no, full_name, email, address, phones, joined_on) VALUES
  ('S-001', 'Amina Bensalem', 'amina.bensalem@seed.dz',
   ROW('5 Rue Larbi Ben M''hidi', 'Constantine', '25000', 'Constantine')::address_t, ARRAY['0550000001'], DATE '2023-09-10'),
  ('S-002', 'Yacine Boudiaf', 'yacine.boudiaf@seed.dz',
   ROW('18 Cite Boussouf', 'Constantine', '25000', 'Constantine')::address_t, ARRAY['0660000002','0770000002'], DATE '2022-02-01'),
  ('S-003', 'Lina Haddad', 'lina.haddad@seed.dz',
   ROW('UV 14', 'El Khroub', '25100', 'Constantine')::address_t, ARRAY['0550000003'], DATE '2024-10-05'),
  ('S-004', 'Karim Mansouri', 'karim.mansouri@seed.dz',
   ROW('3 Rue Didouche Mourad', 'Constantine', '25000', 'Constantine')::address_t, ARRAY['0770000004'], DATE '2021-06-20'),
  ('S-005', 'Sara Ait Ali', 'sara.aitali@seed.dz',
   ROW('7 Cite Daksi', 'Constantine', '25000', 'Constantine')::address_t, '{}', DATE '2024-01-12'),
  ('S-006', 'Omar Zerrouki', 'omar.zerrouki@seed.dz',
   NULL, ARRAY['0660000006'], DATE '2019-03-03');

-- Status changes go through UPDATE so the member trigger writes audit rows
UPDATE member SET status = 'suspended' WHERE card_no = 'S-005';
UPDATE member SET status = 'expired'   WHERE card_no = 'S-006';

-- Loans (due = borrowed + 14). The trigger marks OPEN loans' copies on_loan.
INSERT INTO loan(copy_id, member_id, borrowed_on, due_on, returned_on)
SELECT c.copy_id, m.member_id, v.b, v.b + 14, v.r
FROM (VALUES
  ('SEED-001', 'S-001', DATE '2026-09-01', DATE '2026-09-10'),   -- Mockingbird, returned on time
  ('SEED-006', 'S-002', DATE '2026-09-05', DATE '2026-09-30'),   -- Fundamentals, 11 days late -> unpaid fine
  ('SEED-011', 'S-004', DATE '2026-08-01', DATE '2026-08-20'),   -- Algorithms, 5 days late -> paid fine
  ('SEED-029', 'S-001', current_date - 5,  NULL),                -- Le Petit Prince, open, on time
  ('SEED-021', 'S-003', current_date - 30, NULL),                -- Nedjma, open, 16 days overdue
  ('SEED-024', 'S-004', current_date - 20, NULL)                 -- La Grande Maison, open, 6 days overdue
) AS v(barcode, card, b, r)
JOIN copy   c ON c.barcode = v.barcode
JOIN member m ON m.card_no = v.card;

-- Fines for the late returned loans, computed by our own function
INSERT INTO fine(loan_id, amount, issued_on, paid_on)
SELECT l.loan_id, fn_calc_fine(l.loan_id), l.returned_on,
       CASE WHEN m.card_no = 'S-004' THEN l.returned_on + 2 END    -- S-004 paid, S-002 did not
FROM loan l
JOIN member m ON m.member_id = l.member_id
WHERE m.card_no LIKE 'S-%'
  AND l.returned_on > l.due_on;

INSERT INTO reservation(member_id, title_id, status)
SELECT m.member_id, t.title_id, v.st
FROM (VALUES
  ('S-003', '9781449373320', 'waiting'),
  ('S-001', '9782020000011', 'ready')
) AS v(card, isbn, st)
JOIN member m ON m.card_no = v.card
JOIN title  t ON t.isbn    = v.isbn;

REFRESH MATERIALIZED VIEW mv_branch_monthly_stats;
ANALYZE;
