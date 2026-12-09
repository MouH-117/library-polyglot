-- Removes only the rows created by demo/00_setup.sql and by the demo itself.
-- Child rows are deleted before their parents (foreign keys).
-- Audit rows are kept on purpose: audit history is never deleted.
BEGIN;
DELETE FROM fine
WHERE loan_id IN (SELECT l.loan_id
                  FROM loan l
                  JOIN member m ON m.member_id = l.member_id
                  WHERE m.card_no LIKE 'D-%');
DELETE FROM loan        WHERE member_id IN (SELECT member_id FROM member WHERE card_no LIKE 'D-%');
DELETE FROM reservation WHERE member_id IN (SELECT member_id FROM member WHERE card_no LIKE 'D-%');
DELETE FROM copy        WHERE barcode LIKE 'DEMO-%';
DELETE FROM title       WHERE isbn = '9780000000099';
DELETE FROM member      WHERE card_no LIKE 'D-%';
DELETE FROM branch      WHERE name = 'Demo Branch';
DELETE FROM category    WHERE name = 'Demo';
COMMIT;
