# Library Network: Polyglot Persistence Capstone

A network of public library branches sharing one book catalogue (books only). Members borrow physical copies held at different branches, reserve titles that are not available, and pay fines for late returns.

The system uses **the right database for each job**:

| Part | Engine | Role |
|---|---|---|
| **1. Object-relational core** | PostgreSQL 18 | The whole domain: normalized schema, business rules in PL/pgSQL, concurrency-safe borrowing, views, roles and row-level security |
| **2. NoSQL store** | MongoDB 7 | The book catalogue as nested documents (authors, subjects, editions, reviews) |
| **3. Performance study** | PostgreSQL 18 | ~500k loans, `EXPLAIN (ANALYZE, BUFFERS)` before/after B-tree, partial and GIN indexes |

```mermaid
flowchart LR
    subgraph PG["PostgreSQL 18 (profile: sql)"]
        direction TB
        S["Schema and constraints<br/>01_schema, 02_audit"]
        L["PL/pgSQL, views, security<br/>03 to 07"]
        V["Volume + seed data<br/>09_volume, 10_seed"]
        S --> L --> V
    end
    subgraph MG["MongoDB 7 (profile: doc)"]
        B[("library.books<br/>~50,000 documents")]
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
7. [Known limitations](#known-limitations)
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
```

Wait until the init scripts have **finished**. The container can report `healthy` before that (PostgreSQL runs a temporary server during init), so check the log instead. Repeat until the last line appears (1 to 3 minutes, the volume loads 500k loans):

```bash
docker compose --profile sql logs postgres | grep -E "running /docker-entrypoint|init process complete|ERROR"
```

Expected: one `running` line per file from `01_schema.sql` to `10_seed.sql`, then `PostgreSQL init process complete; ready for start up.`, and no `ERROR`.

```bash
docker exec -it advdb-postgres psql -U student -d advdb -c '\dt'
```

Then load MongoDB (Part 2) and run the demos and the study as described below.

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
│   ├── 07_security.sql       # roles, GRANT/REVOKE, row-level security on loan
│   ├── 09_volume.sql         # bulk data for the performance study
│   └── 10_seed.sql           # small readable dataset for the demo
├── demo/
│   ├── 00_setup.sql          # data for the two-terminal concurrency demo
│   └── 99_cleanup.sql        # removes only the demo rows
├── mongo/                    # Part 2: export, enrich, queries, model, justification
├── perf/                     # Part 3: queries, indexes, raw results, before/after table
└── docs/                     # report sections, slide outlines, ER diagram
```

There is no `08_` file on purpose: `10_seed.sql` runs after `09_volume.sql`, so the volume's random member ids never land on the seed members and their demo states stay predictable.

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
| `trg_loan_after_change` | AFTER INSERT/UPDATE trigger on `loan` | Marks the copy `on_loan` for a new open loan, `available` again on return (never revives a `lost`/`repair` copy), and writes `loan_audit`. A historical loan inserted with `returned_on` already set does not change the copy |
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

Load the demo data:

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

Prompt hints: `advdb=*#` means a transaction is open, `advdb=!#` means it was aborted (type `ROLLBACK;`).

To repeat the demo, quit both psql sessions (`\q`), remove only the demo rows, and load the setup again:

```bash
docker exec -i advdb-postgres psql -U student -d advdb -v ON_ERROR_STOP=1 < demo/99_cleanup.sql
docker exec -i advdb-postgres psql -U student -d advdb -v ON_ERROR_STOP=1 < demo/00_setup.sql
```

The cleanup deletes child rows before parents (foreign keys) inside one transaction and keeps audit rows, because audit history is never deleted.

### Views

| Object | Type | Purpose |
|---|---|---|
| `v_overdue_loans` | view | Open loans past their due date with member, book, branch, days overdue and fine so far. Always current. Runs with `security_invoker = true`, so row-level security applies through it |
| `mv_branch_monthly_stats` | materialized view | Loans and still-open loans per branch per month over the whole history. Stored for fast reads; refresh with `REFRESH MATERIALIZED VIEW CONCURRENTLY mv_branch_monthly_stats;` (allowed by the unique index `uq_mv_branch_month`) |

Quick checks:

```sql
SELECT * FROM v_overdue_loans ORDER BY days_overdue DESC LIMIT 5;
SELECT * FROM mv_branch_monthly_stats ORDER BY month DESC, loans DESC LIMIT 5;
SELECT table_name, operation, count(*) FROM audit_log GROUP BY 1, 2;
```

### Seed data (`10_seed.sql`)

A small readable dataset for the demo: 11 real book titles, 12 authors, 3 Constantine branches, 33 copies (`SEED-001` to `SEED-033`, every title in every branch) and 6 members in known states. Every row is found by its natural key (ISBN, card number, barcode, name), never by a generated id.

| Member | State | Shows |
|---|---|---|
| S-001 Amina Bensalem | one returned loan, one open loan, one reservation | row-level security (sees 2 loans) |
| S-002 Yacine Boudiaf | unpaid fine of 110 DA | `sp_borrow_copy` refuses: unpaid fine |
| S-003 Lina Haddad | *Nedjma* 16 days overdue | `v_overdue_loans`, fine 160 DA |
| S-004 Karim Mansouri | *La Grande Maison* 6 days overdue, one paid fine | `v_overdue_loans`, fine 60 DA |
| S-005 Sara Ait Ali | suspended (set by UPDATE, audited) | `sp_borrow_copy` refuses: suspended |
| S-006 Omar Zerrouki | expired (set by UPDATE, audited) | `member_audit` row |

```sql
SELECT member_name, book, days_overdue, fine_so_far FROM v_overdue_loans WHERE email LIKE '%@seed.dz';
SELECT * FROM fn_available_copies((SELECT title_id FROM title WHERE isbn = '9782020000011'));  -- Nedjma
SELECT member_id, card_no, full_name, status FROM member WHERE card_no LIKE 'S-%';
```

### Security (`07_security.sql`)

```mermaid
flowchart TB
    PUB["PUBLIC<br/>default privileges revoked"]
    subgraph STAFF["Staff group roles (NOLOGIN)"]
        direction TB
        ADM["lib_admin<br/>all privileges"]
        WR["app_write<br/>INSERT and UPDATE, EXECUTE borrow and return<br/>no DELETE on loan and fine"]
        RD["app_read<br/>SELECT on all tables and views"]
        ADM -- inherits --> WR
        WR -- inherits --> RD
    end
    MP["member_portal<br/>catalogue tables + own loans only"]
    U1["admin_demo"] --> ADM
    U2["librarian_demo"] --> WR
    U3["reader_demo"] --> RD
    U4["member_demo"] --> MP
    LOAN[("loan<br/>row-level security")]
    RD -- "policy loan_staff_all: every row" --> LOAN
    MP -- "policy loan_member_own: member_id = app.member_id" --> LOAN
```

| Role (NOLOGIN group) | Who | Privileges |
|---|---|---|
| `app_read` | reporting, front desk | `SELECT` on all tables and views |
| `app_write` (inherits `app_read`) | librarians | `INSERT`/`UPDATE` on operational tables, `EXECUTE` on `sp_borrow_copy` / `sp_return_copy`; **no** `DELETE` on loans or fines; audit tables insert-only |
| `lib_admin` (inherits `app_write`) | administrator | everything |
| `member_portal` | members (online portal) | catalogue tables + **only their own loans** |

Demo logins: `reader_demo`, `librarian_demo`, `admin_demo`, `member_demo` (password = user name, demo only).

- **Least privilege:** defaults are revoked from `PUBLIC` (tables and procedures), then each role gets only what it needs.
- **Group roles vs login roles:** privileges are granted to NOLOGIN groups; people log in as users that are members of a group.
- **Row-level security on `loan`:** staff see every row (`loan_staff_all`); `member_portal` sees only rows where `member_id = current_setting('app.member_id')` (`loan_member_own`). With no setting, it sees nothing.
- **`v_overdue_loans` uses `security_invoker = true`:** otherwise the view would run with its owner's rights and bypass row-level security.
- Superusers and the table owner (`student`) bypass row-level security, so tests use `SET ROLE` or a demo login.

Row-level security demo (look up the ids first as `student`, member logins cannot read `member`):

```bash
docker exec -it advdb-postgres psql -U student -d advdb -c "SELECT member_id, card_no, full_name FROM member WHERE card_no IN ('S-001','S-003');"
docker exec -it advdb-postgres psql -U member_demo -d advdb
```
```sql
SELECT count(*) FROM loan;                      -- 0: no member set
SET app.member_id = '<member id of S-003>';     -- replace with the number, e.g. '5009'
SELECT loan_id, borrowed_on, due_on FROM loan;  -- only Lina's loan
UPDATE loan SET due_on = due_on + 30;           -- ERROR: permission denied
```

Inspect the model: `\du` (roles and memberships), `\dp loan` (privileges), `\d loan` (policies at the bottom).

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

The export also contains the 11 seed books, so readable documents are available for the demo, for example `db.books.findOne({ isbn: '9782020000011' })` (*Nedjma*).

### Load and run

PostgreSQL must have finished its init first (see [Quick start](#quick-start)), because the documents are built from its data.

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

Volume loaded by `09_volume.sql`: 50,000 titles, 60,000 copies, 5,000 members, **500,000 returned loans + 2,000 open loans**, and fines for late returns (about 86 MB in total). The loan trigger is disabled during the bulk load only, and `copy.status` is corrected afterwards.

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

## Known limitations

- **Audit ids:** inheritance does not enforce `audit_id` uniqueness across the child audit tables (unique in practice through the shared sequence).
- **Row-level security relies on a session setting:** `app.member_id` must be set by a trusted backend after authenticating the member; a member with a raw SQL connection could set another id.
- **MongoDB sync:** changes in PostgreSQL (for example an author's name) require re-running the export and import; the two stores are eventually consistent.
- **Generated catalogue data:** editions and reviews are generated by `enrich.js`, since PostgreSQL has no such tables.

---

## Team

| Member | Main responsibility |
|---|---|
| Mohamed Dafri | Part 1: PostgreSQL object-relational core |
| Louai Laouamri | Part 2: MongoDB book catalogue |
| Khalil Meraihi | Part 3: performance study |

Every member can explain both the PostgreSQL and the MongoDB parts in the defense.
