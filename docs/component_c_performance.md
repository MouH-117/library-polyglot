# Component C - Performance and Tuning

## Purpose

Component C measures three representative reads against the PostgreSQL library core,
adds indexes for those access patterns, and compares plans and execution costs.

## Volume

The clean volume script inserts 50,000 titles, 60,000 copies, 5,000 members,
500,000 returned loans, 2,000 open loans, and approximately 30% fines for late returns.
The main event table is therefore large enough to exercise sequential scans and indexed plans.

The loan trigger is disabled only during bulk loading and restored immediately afterward.
Because the trigger normally maintains `copy.status`, the script explicitly marks copies used
by open loans as `on_loan`. Open loans are selected only for distinct copies, preserving the
partial unique index `uq_loan_one_open_per_copy`.

## Queries

Q1 searches open loans for one frequently occurring member. It is paired with a partial B-tree
on `loan(member_id)` restricted to `returned_on IS NULL`.

Q2 searches titles whose array contains `databases`. It is paired with a GIN index because
PostgreSQL array containment is not efficiently represented by an ordinary B-tree.

Q3 finds loans by branch for one June date range. It is paired with a B-tree on
`loan(borrowed_on)` and includes `copy_id` for the join.

## Measurement method

Each query file run uses `EXPLAIN (ANALYZE, BUFFERS)`. The file is run twice and the second
warm result is retained, so before and after executions use the same in-memory cache model.
The key evidence is the top-level scan node, actual and estimated rows, execution time, and
shared-buffer hits and reads.

## Results

Measured results are recorded in [before_after.md](../perf/before_after.md). Raw warm
`EXPLAIN (ANALYZE, BUFFERS)` output is retained in
[results_before.txt](../perf/results_before.txt) and
[results_after.txt](../perf/results_after.txt). The write measurements are in
[results_write_before.txt](../perf/results_write_before.txt) and
[results_write_after.txt](../perf/results_write_after.txt).

The measured warm execution times were 0.492 ms to 0.132 ms for Q1, 13.588 ms to
2.591 ms for Q2, and 44.750 ms to 30.088 ms for Q3. The 100,000-row insert benchmark
keeps the normal loan trigger enabled and rose from 9286.966 ms to 10153.105 ms after indexing.

## Trade-off

Indexes improve reads but consume storage and slow writes because every insert or update of an
indexed column maintains the index entries. GIN is the most expensive of the three because it
stores postings for array elements. The partial member index is comparatively small because it
contains only open loans. These costs are justified by a library workload that performs catalog
and loan reads much more often than it inserts loans.
