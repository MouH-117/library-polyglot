-- Q1: partial index; only open loans belong in the index.
CREATE INDEX idx_loan_member_open
    ON loan (member_id)
    WHERE returned_on IS NULL;

-- Q2: GIN supports array containment (@>) and overlap (&&).
CREATE INDEX idx_title_keywords_gin
    ON title USING GIN (keywords);

-- Q3: B-tree range index. copy_id is included for the join.
CREATE INDEX idx_loan_borrowed_on
    ON loan (borrowed_on)
    INCLUDE (copy_id);

VACUUM ANALYZE loan;
ANALYZE title;
