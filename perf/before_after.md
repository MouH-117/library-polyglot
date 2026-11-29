# Component C: Before and After Results

Captured on PostgreSQL 18 from a clean rebuild with 50,000 titles, 60,000 copies,
5,000 members, 500,000 returned loans, and 2,000 open loans. Each query file was run
twice and the second warm run was retained for before and after.

| Query | Before plan | Before time | After plan | After time | Speedup | Buffers before / after |
|---|---|---:|---|---:|---:|---|
| Q1 open loans for a member | Bitmap Heap Scan using `uq_loan_one_open_per_copy`, 1,995 rows removed | 0.492 ms | Nested Loop + `idx_loan_member_open` Index Scan | 0.132 ms | 3.73x | 58 / 43 shared hits |
| Q2 titles containing `databases` | Sequential Scan | 13.588 ms | Bitmap Heap Scan + GIN Bitmap Index Scan | 2.591 ms | 5.24x | 863 / 851 shared hits |
| Q3 loans per branch, June 2024 | Parallel Sequential Scan on `loan` | 44.750 ms | Index Only Scan using `idx_loan_borrowed_on` | 30.088 ms | 1.49x | 5,260 / 580 shared hits |

## Q1 - open loans for one member

Before, PostgreSQL used the existing open-loan unique index
`uq_loan_one_open_per_copy`, then filtered for the selected member and removed 1,995 rows.
After, the partial index `idx_loan_member_open ON loan(member_id) WHERE returned_on IS NULL`
was used directly. Execution time fell from 0.492 ms to 0.132 ms (3.73x faster), and top-level
shared buffer hits fell from 58 to 43.

## Q2 - array keyword search

Before, Q2 used a sequential scan and removed 46,405 nonmatching titles.
After, the GIN index `idx_title_keywords_gin ON title USING GIN (keywords)` produced a
Bitmap Index Scan feeding a Bitmap Heap Scan. Execution time fell from 13.588 ms to
2.591 ms (5.24x faster). Shared buffer hits changed from 863 to 851.

## Q3 - loans by branch in one month

Before, Q3 used a parallel sequential scan on `loan`. After, PostgreSQL used the covering
B-tree `idx_loan_borrowed_on ON loan(borrowed_on) INCLUDE (copy_id)` as an Index Only Scan
with no heap fetches. Execution time fell from 44.750 ms to 30.088 ms (1.49x faster).
Shared buffer hits fell sharply from 5,260 to 580.

## Index trade-off

All three indexes add maintenance cost to inserts and updates. The 100,000-row insert
benchmark in `03_write_benchmark.sql` keeps `trg_loan_after_change` enabled and rolls
back only the benchmark transaction. It took 9286.966 ms before indexing and 10153.105 ms
after indexing, about 866.139 ms (9.33%) slower. This includes normal trigger work:
copy-status updates and loan-audit inserts. The additional GIN, partial, and range indexes
therefore trade lower read cost for more write, trigger, and storage cost.

Measured Component C index sizes:

| Index | Size |
|---|---:|
| `idx_loan_borrowed_on` | 18 MB |
| `idx_title_keywords_gin` | 336 kB |
| `idx_loan_member_open` | 64 kB |

Raw output is retained in `results_before.txt`, `results_after.txt`,
`results_write_before.txt`, and `results_write_after.txt`.
