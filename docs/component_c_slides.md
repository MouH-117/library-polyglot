# Component C - Slides

## 1. System and Scope

Library network; PostgreSQL core; Component C tunes the loan and catalog workloads.

## 2. Data Volume

50,000 titles, 60,000 copies, 5,000 members, 500,000 returned loans, 2,000 open loans.

## 3. Why These Queries

Open-loan lookup, keyword search, and a monthly branch aggregate represent different access patterns.

## 4. Q1 and Partial Index

The partial B-tree indexes only open loans and matches `returned_on IS NULL`.

## 5. Q2 and GIN

Array containment uses GIN to map each keyword to matching title rows.

## 6. Q3 and Range Index

A B-tree on `borrowed_on` supports the month range; `copy_id` is included for the join.

## 7. Before Results

Warm results: Q1 used a bitmap scan with 1,995 filtered open-loan rows in 0.492 ms;
Q2 used a sequential title scan in 13.588 ms; Q3 used a parallel sequential loan scan
in 44.750 ms.

## 8. After Results

Warm results: Q1 used `idx_loan_member_open` in 0.132 ms (3.73x);
Q2 used `idx_title_keywords_gin` in 2.591 ms (5.24x);
Q3 used `idx_loan_borrowed_on` as an index-only scan in 30.088 ms (1.49x).

## 9. Buffer Impact

Top-level shared buffer hits: Q1 58 -> 43, Q2 863 -> 851, and Q3 5,260 -> 580.
The largest buffer impact is Q3, while Q2's gain is primarily CPU/scan work.

## 10. Index Trade-off

Measured sizes: `idx_loan_borrowed_on` 18 MB, `idx_title_keywords_gin` 336 kB,
and `idx_loan_member_open` 64 kB. With the loan trigger enabled, the 100,000-loan
write benchmark took 9,286.966 ms before indexing and 10,153.105 ms after indexing
(9.33% slower).
