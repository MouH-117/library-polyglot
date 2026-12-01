# Library Network: Polyglot Persistence Capstone

A network of public library branches sharing one book catalogue (books only). Members borrow physical copies held at different branches, reserve titles that are not available, and pay fines for late returns.

The system uses **the right database for each job**:

| Part | Engine | Role |
|---|---|---|
| **1. Object-relational core** | PostgreSQL 18 | The whole domain: normalized schema, business rules in PL/pgSQL, concurrency-safe borrowing, views |
| **2. NoSQL store** | MongoDB 7 | The book catalogue as nested documents (authors, subjects, editions, reviews) |
| **3. Performance study** | PostgreSQL 18 | ~500k loans, `EXPLAIN (ANALYZE, BUFFERS)` before/after B-tree, partial and GIN indexes |

```mermaid
flowchart LR
    subgraph PG["PostgreSQL 18 (profile: sql)"]
        direction TB
        S["Schema, constraints<br/>01_schema, 02_audit"]
        L["PL/pgSQL logic<br/>03 to 06"]
        V["Volume data<br/>09_volume"]
        S --> L --> V
    end
    subgraph MG["MongoDB 7 (profile: doc)"]
        B[("library.books<br/>50,000 documents")]
    end
    V -- "export_titles.sql<br/>(JSON lines)" --> I["mongoimport"]
    I --> B
    E["enrich.js<br/>editions + reviews"] --> B
    Q["queries.js"] --> B
    P["perf/ queries + indexes"] --> PG
```

---

## Contents

1. [Requirements](#requirements)
2. [Quick start](#quick-start)
3. [Repository layout](#repository-layout)
4. [Part 1: PostgreSQL object-relational core](#part-1-postgresql-object-relational-core)
5. [Part 2: MongoDB book catalogue](#part-2-mongodb-book-catalogue)
6. [Part 3: Performance study](#part-3-performance-study)
7. [Known issues and next steps](#known-issues-and-next-steps)
8. [Team](#team)

---

## Requirements

- Docker with Docker Compose.
- The course lab `docker-compose.yml` is used **unchanged** (no new services, no version changes).
- **Windows:** run the commands in **Git Bash** (they use `<` redirection). In PowerShell, use `Get-Content file.sql | docker exec -i ...` instead.

| Service | Container | Profile | Port | Credentials |
|---|---|---|---|---|
| PostgreSQL 18 | `advdb-postgres` | `sql` | 5432 | user `student`, password `student`, database `advdb` |
| MongoDB 7.0 | `advdb-mongo` | `doc` | 27017 | user `student`, password `student`, auth database `admin` |

> Every compose command needs the `--profile` flag: without it, no service starts.

---

## Quick start

Clean rebuild of everything (this is the reproducibility test):

```bash
docker compose --profile sql --profile doc down -v
docker compose --profile sql --profile doc up -d
docker compose --profile sql --profile doc ps      # wait until advdb-postgres is "healthy" (volume load: 1 to 3 min)
docker exec -it advdb-postgres psql -U student -d advdb -c '\dt'
```

Then load MongoDB (Part 2) and run the studies (Parts 1 and 3) as described below.

- `docker compose --profile sql --profile doc down` stops the services and **keeps** the data.
- `down -v` also **deletes** the data volumes. PostgreSQL init scripts only run on an empty volume.

---

## Repository layout

```
library-polyglot/
├── docker-compose.yml        # course lab, unchanged
├── postgres/initdb/          # run automatically, in filename order, on an empty volume
│   ├── 01_schema.sql         # composite type, 10 tables, constraints, partial unique indexes
│   ├── 02_audit.sql          # audit tables using table inheritance
│   ├── 03_functions.sql      # fn_calc_fine, fn_available_copies
│   ├── 04_triggers.sql       # loan -> copy status + audit, member status audit
│   ├── 05_procedures.sql     # sp_borrow_copy (row locking), sp_return_copy
│   ├── 06_views.sql          # v_overdue_loans, mv_branch_monthly_stats
│   └── 09_volume.sql         # bulk data for the performance study
├── demo/00_setup.sql         # data for the two-terminal concurrency demo
├── mongo/                    # Part 2: export, enrich, queries, model, justification
├── perf/                     # Part 3: queries, indexes, raw results, before/after table
└── docs/                     # report sections, slide outlines, ER diagram
```

The gap in numbering is intentional: `07_security.sql` and `10_seed.sql` are planned (see [Known issues](#known-issues-and-next-steps)).

---

## Part 1: PostgreSQL object-relational core

### ER diagram

```mermaid
erDiagram
    CATEGORY     ||--o{ TITLE        : classifies
    TITLE        ||--o{ TITLE_AUTHOR : "written by"
    AUTHOR       ||--o{ TITLE_AUTHOR : writes
    TITLE        ||--o{ COPY         : "has copies"
    BRANCH       ||--o{ COPY         : holds
    COPY         ||--o{ LOAN         : "lent in"
    MEMBER       ||--o{ LOAN         : borrows
    LOAN         ||--o| FINE         : "may incur"
    MEMBER       ||--o{ RESERVATION  : places
    TITLE        ||--o{ RESERVATION  : "reserved in"

    BRANCH {
        serial branch_id PK
        text name UK
        address_t address
        text phone
        date opened_on
    }
    CATEGORY {
        serial category_id PK
        text name UK
    }
    AUTHOR {
        serial author_id PK
        text full_name
        int born_year
    }
    TITLE {
        serial title_id PK
        varchar isbn UK
        text name
        int published_year
        int pages
        text language
        int category_id FK
        text_array keywords
    }
    TITLE_AUTHOR {
        int title_id PK,FK
        int author_id PK,FK
    }
    COPY {
        serial copy_id PK
        int title_id FK
        int branch_id FK
        text barcode UK
        text status
        date acquired_on
    }
    MEMBER {
        serial member_id PK
        text card_no UK
        text full_name
        text email UK
        address_t address
        text_array phones
        date joined_on
        text status
    }
    LOAN {
        bigserial loan_id PK
        int copy_id FK
        int member_id FK
        date borrowed_on
        date due_on
        date returned_on
    }
    FINE {
        serial fine_id PK
        bigint loan_id FK,UK
        numeric amount
        date issued_on
        date paid_on
    }
    RESERVATION {
        serial reservation_id PK
        int member_id FK
        int title_id FK
        timestamptz reserved_at
        text status
    }
```

Audit trail (table inheritance, no foreign keys):

```mermaid
classDiagram
    class audit_log {
        bigserial audit_id PK
        text table_name
        text operation
        timestamptz changed_at
        text changed_by
    }
    class loan_audit {
        bigint loan_id
        int copy_id
        int member_id
        date old_returned_on
        date new_returned_on
    }
    class member_audit {
        int member_id
        text old_status
        text new_status
    }
    audit_log <|-- loan_audit : INHERITS
    audit_log <|-- member_audit : INHERITS
```

**13 tables:** 10 domain tables + `audit_log` and its two children.

### Constraints that carry business rules

| Rule | Implementation |
|---|---|
| ISBN format | `CHECK (isbn ~ '^[0-9]{9}[0-9X]$' OR isbn ~ '^[0-9]{13}$')`, `UNIQUE` |
| Copy status | `CHECK (status IN ('available','on_loan','lost','repair'))` |
| Member status | `CHECK (status IN ('active','suspended','expired'))` |
| Loan dates | `CHECK (due_on >= borrowed_on)`, `CHECK (returned_on IS NULL OR returned_on >= borrowed_on)` |
| One open loan per copy | partial unique index `uq_loan_one_open_per_copy ON loan(copy_id) WHERE returned_on IS NULL` |
| One active reservation per member and title | partial unique index `uq_reservation_active ... WHERE status IN ('waiting','ready')` |
| At most one fine per loan, never negative | `fine.loan_id UNIQUE`, `CHECK (amount >= 0)` |

### Object-relational features

| Feature | Where | Why it fits |
|---|---|---|
| **Composite type** `address_t (street, city, postal_code, wilaya)` | `branch.address`, `member.address` | One structured value reused by two tables, never queried on its own |
| **Array columns** `text[]` | `title.keywords`, `member.phones` | Small flat lists, filtered (`@>`, GIN-indexed) but never joined. A deliberate 1NF exception; authors stay normalized through `title_author` |
| **Table inheritance** | `loan_audit`, `member_audit` `INHERITS (audit_log)` | Shared audit columns, child-specific columns; `SELECT * FROM audit_log` reads the whole trail. Not used for `member`/`copy`, because children do not inherit PK/UNIQUE/FK constraints and `loan` needs real foreign keys |

### PL/pgSQL

| Object | Type | What it does |
|---|---|---|
| `fn_calc_fine(loan_id)` | function | Late fee: 10 DA per overdue day, capped at 1000 DA (uses today for open loans) |
| `fn_available_copies(title_id)` | function (returns table) | Available copies of a book per branch |
| `trg_loan_after_change` | AFTER INSERT/UPDATE trigger on `loan` | Marks the copy `on_loan` / `available` again on return (never revives a `lost`/`repair` copy) and writes `loan_audit` |
| `trg_member_status` | AFTER UPDATE OF status trigger on `member` | Writes `member_audit` only when the status really changes (`WHEN` clause) |
| `sp_borrow_copy(member_id, copy_id, INOUT loan_id)` | procedure | Transaction-safe borrow: member active, copy available, no unpaid fine, fewer than 5 open loans, then a 14-day loan |
| `sp_return_copy(loan_id, INOUT fine)` | procedure | Refuses a double return, closes the loan, records the fine if > 0 |

### The transaction-safe operation: borrowing a copy

| Anomaly | Without protection | Fix in `sp_borrow_copy` |
|---|---|---|
| **Double lending** (check-then-act race, a lost-update pattern) | Two members read the last copy as `available` and both insert a loan | `SELECT ... FROM copy ... FOR UPDATE`: the second transaction waits, then re-reads the committed row under READ COMMITTED, sees `on_loan` and is refused |
| **Write skew on the 5-loan limit** | Two borrows by one member on *different* copies both count 4 open loans and both insert | `SELECT ... FROM member ... FOR UPDATE` first: all borrows by one member take turns |

- **Lock order** is always member, then copy, which prevents deadlocks.
- **Safety net:** `uq_loan_one_open_per_copy` makes the database reject a second open loan on a copy even if the code had a bug.
- **READ COMMITTED + explicit row locks instead of SERIALIZABLE:** only conflicting transactions wait, and no transaction fails with a serialization error that the client would have to retry.

```mermaid
sequenceDiagram
    participant A as Session A (member D-1)
    participant DB as PostgreSQL
    participant B as Session B (member D-2)
    A->>DB: BEGIN, then CALL sp_borrow_copy(D-1, DEMO-5)
    DB-->>A: copy row locked (FOR UPDATE), loan created
    B->>DB: BEGIN, then CALL sp_borrow_copy(D-2, DEMO-5)
    Note over B,DB: B waits on the copy row lock
    A->>DB: COMMIT
    DB-->>B: re-reads the row, status is on_loan
    DB-->>B: ERROR, copy is not available (status on_loan)
```

### Live concurrency demo (two terminals)

Load the demo data once:

```bash
docker exec -i advdb-postgres psql -U student -d advdb -v ON_ERROR_STOP=1 < demo/00_setup.sql
```

Open **two** terminals (A and B) and run in each:

```bash
docker exec -it advdb-postgres psql -U student -d advdb
```
```sql
SELECT (SELECT member_id FROM member WHERE card_no='D-1') AS m1,
       (SELECT member_id FROM member WHERE card_no='D-2') AS m2,
       (SELECT member_id FROM member WHERE card_no='D-3') AS m3,
       (SELECT copy_id FROM copy WHERE barcode='DEMO-5') AS c5,
       (SELECT copy_id FROM copy WHERE barcode='DEMO-6') AS c6,
       (SELECT copy_id FROM copy WHERE barcode='DEMO-7') AS c7 \gset
```

**Demo 1: double lending (same copy, two members)**

| Step | Terminal | Command | Result |
|---|---|---|---|
| 1 | A | `BEGIN; CALL sp_borrow_copy(:m1, :c5, NULL);` | loan created, not committed |
| 2 | B | `BEGIN; CALL sp_borrow_copy(:m2, :c5, NULL);` | **waits** |
| 3 | A | `COMMIT;` | |
| 4 | B | (unblocks) | `ERROR: Copy ... is not available (status: on_loan)`, then `ROLLBACK;` |

**Demo 2: write skew (member D-3 already has 4 open loans)**

| Step | Terminal | Command | Result |
|---|---|---|---|
| 1 | A | `BEGIN; CALL sp_borrow_copy(:m3, :c6, NULL);` | 5th loan created |
| 2 | B | `BEGIN; CALL sp_borrow_copy(:m3, :c7, NULL);` | **waits** on the member row |
| 3 | A | `COMMIT;` | |
| 4 | B | (unblocks) | `ERROR: Member ... reached the limit of 5 open loans`, then `ROLLBACK;` |

To run the demo again, rebuild with `down -v` / `up -d` (a cleanup script is planned).

### Views

| Object | Type | Purpose |
|---|---|---|
| `v_overdue_loans` | view | Open loans past their due date with member, book, branch, days overdue and fine so far. Always current. |
| `mv_branch_monthly_stats` | materialized view | Loans and still-open loans per branch per month over the whole history. Stored for fast reads; refresh with `REFRESH MATERIALIZED VIEW CONCURRENTLY mv_branch_monthly_stats;` (allowed by the unique index `uq_mv_branch_month`) |

Quick checks:

```sql
SELECT * FROM v_overdue_loans ORDER BY days_overdue DESC LIMIT 5;
SELECT * FROM mv_branch_monthly_stats ORDER BY month DESC, loans DESC LIMIT 5;
SELECT * FROM fn_available_copies(1);
SELECT table_name, operation, count(*) FROM audit_log GROUP BY 1, 2;
```

---

## Part 2: MongoDB book catalogue

### Slice and justification

The **book catalogue** lives in MongoDB: each book with its authors, category, subjects, editions and reviews. Loans, copies, members and fines stay in PostgreSQL because they need foreign keys, constraints and transactions.

The main access pattern is the **book page**: one ISBN, read as a whole object. In MongoDB this is one indexed read with no join. In PostgreSQL it would need two more tables (`edition`, `review`) and 5 joins, then reassembling the rows into one object. Trade-offs: no foreign keys (review `member_id` is not enforced), author data is duplicated, and the two stores are only eventually consistent. Full text: [`mongo/justification.md`](mongo/justification.md).

### Native model: `library.books`

```json
{
  "isbn": "9990000000042",
  "title": "Book 42",
  "language": "fr",
  "pages": 317,
  "published_year": 1961,
  "category": "Category 31",
  "subjects": ["politics", "art", "algeria"],
  "authors":  [{ "name": "Author 2884", "born_year": 1967 }],
  "editions": [{ "edition": 1, "year": 1961, "publisher": "Editions A", "format": "hardcover", "price_da": 714 }],
  "reviews":  [{ "member_id": 2690, "rating": 5, "text": "Review 1", "date": "2024-01-23T00:00:00Z" }]
}
```

```mermaid
flowchart TB
    D["books document (one per ISBN)"]
    D --> F["scalar fields<br/>isbn, title, language, pages,<br/>published_year, category"]
    D --> SU["subjects: array of strings"]
    D --> AU["authors: embedded array<br/>{name, born_year}"]
    D --> ED["editions: embedded array (1 to 3)<br/>{edition, year, publisher, format, price_da}"]
    D --> RV["reviews: embedded array (0 to 8)<br/>{member_id, rating, text, date}"]
    RV -. "member_id refers to PostgreSQL member<br/>(not enforced)" .-> PGM[("PostgreSQL member")]
```

Indexes: unique `{isbn}`, multikey `{subjects}`, `{category}`, text `{title, subjects}`. More detail: [`mongo/model.md`](mongo/model.md).

### Load and run

PostgreSQL must be up and `healthy` first, because the documents are built from its data.

```bash
docker exec -i advdb-postgres psql -U student -d advdb -At < mongo/export_titles.sql > mongo/titles.ndjson
docker exec -i advdb-mongo mongoimport -u student -p student --authenticationDatabase admin --db library --collection books --drop < mongo/titles.ndjson
docker exec -i advdb-mongo mongosh -u student -p student --authenticationDatabase admin --quiet < mongo/enrich.js
docker exec -i advdb-mongo mongosh -u student -p student --authenticationDatabase admin --quiet < mongo/queries.js
```

`mongo/titles.ndjson` is generated, not committed (see `.gitignore`).

Interactive shell:

```bash
docker exec -it advdb-mongo mongosh -u student -p student --authenticationDatabase admin
```

### Queries (`mongo/queries.js`)

| # | Query | Type |
|---|---|---|
| Q1 | Whole book page by ISBN | point lookup (unique index) |
| Q2 | Books with subject `databases` | multikey index on an array |
| Q3 | Average rating per category | aggregation (`$unwind`, `$group`) |
| Q4 | Top 10 books with at least 5 reviews | aggregation (`$match`, `$addFields`, `$size`) |
| Q5 | Reviews per month | aggregation (`$dateToString`) |
| Q6 | Most prolific authors | aggregation on an embedded array |
| Q7 | Ebook editions under 1000 DA | `$elemMatch` on embedded documents |
| Q8 | Full-text search | text index |
| Q9 | Add a review to one book | atomic single-document write (`$push`) |
| Q10 | `explain` on the subject filter | proof of `IXSCAN` |

Example aggregation (Q3):

```js
db.books.aggregate([
  { $unwind: '$reviews' },
  { $group: { _id: '$category', avg_rating: { $avg: '$reviews.rating' }, n_reviews: { $sum: 1 } } },
  { $sort: { avg_rating: -1 } }, { $limit: 5 }
]);
```

---

## Part 3: Performance study

Volume loaded by `09_volume.sql`: 50,000 titles, 60,000 copies, 5,000 members, **500,000 returned loans + 2,000 open loans**, and fines for late returns. The loan trigger is disabled during the bulk load only, and `copy.status` is corrected afterwards.

### Run the study

```bash
# BEFORE (warm up once, keep the second run)
docker exec -i advdb-postgres psql -U student -d advdb < perf/queries.sql
docker exec -i advdb-postgres psql -U student -d advdb < perf/queries.sql > perf/results_before.txt

# Add the indexes
docker exec -i advdb-postgres psql -U student -d advdb -v ON_ERROR_STOP=1 < perf/02_indexes.sql

# AFTER
docker exec -i advdb-postgres psql -U student -d advdb < perf/queries.sql
docker exec -i advdb-postgres psql -U student -d advdb < perf/queries.sql > perf/results_after.txt

# Write-cost benchmark (run before and after the indexes; 100,000 inserts, rolled back)
docker exec -i advdb-postgres psql -U student -d advdb < perf/03_write_benchmark.sql

# Reset to the "before" state
docker exec -i advdb-postgres psql -U student -d advdb -v ON_ERROR_STOP=1 < perf/99_drop_indexes.sql
```

### Results (PostgreSQL 18, warm runs)

| Query | Index added | Before | After | Speedup |
|---|---|---:|---:|---:|
| Q1 open loans of one member | partial B-tree `loan(member_id) WHERE returned_on IS NULL` | 0.492 ms | 0.132 ms | 3.73x |
| Q2 titles with keyword `databases` | **GIN** `title USING GIN (keywords)` | 13.588 ms (Seq Scan) | 2.591 ms (Bitmap Index Scan) | 5.24x |
| Q3 loans per branch, June 2024 | B-tree `loan(borrowed_on) INCLUDE (copy_id)` | 44.750 ms (Parallel Seq Scan) | 30.088 ms (Index Only Scan) | 1.49x |

**Trade-off:** inserting 100,000 loans took 9,287 ms before and 10,153 ms after indexing (about 9% slower), and the indexes use 18 MB, 336 kB and 64 kB. The library reads far more than it writes, so the cost is acceptable.

Full analysis: [`perf/before_after.md`](perf/before_after.md) and [`docs/component_c_performance.md`](docs/component_c_performance.md).

---

## Known issues and next steps

- **Security (roles, GRANT/REVOKE, row-level security):** not implemented yet.
- **Loan trigger:** a loan inserted with `returned_on` already set still marks the copy `on_loan`. Fix: update the copy only when `returned_on IS NULL`.
- **Demo reset:** `demo/00_setup.sql` cannot run twice without `down -v`. A `demo/99_cleanup.sql` that deletes only the demo rows is planned.
- **Seed data:** a small readable dataset (`10_seed.sql`) is planned for the demo.
- **Audit ids:** inheritance does not enforce `audit_id` uniqueness across child tables (unique in practice through the shared sequence).
- **MongoDB sync:** changes in PostgreSQL require re-running the export and import.

---

## Team

| Member | Main responsibility |
|---|---|
| Mohamed Dafri | Part 1: PostgreSQL object-relational core |
| Louai Laouamri | Part 2: MongoDB book catalogue |
| Khalil Meraihi | Part 3: performance study |
