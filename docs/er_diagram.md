# Library Network - ER Diagram

```mermaid
erDiagram
    BRANCH ||--o{ COPY : holds
    CATEGORY ||--o{ TITLE : classifies
    TITLE ||--o{ COPY : has
    TITLE }o--o{ AUTHOR : "written by"
    MEMBER ||--o{ LOAN : borrows
    COPY ||--o{ LOAN : "is loaned through"
    MEMBER ||--o{ RESERVATION : makes
    TITLE ||--o{ RESERVATION : "is reserved as"
    LOAN ||--o| FINE : generates

    BRANCH {
        int branch_id PK
        text name UK
        address_t address
        text phone
        date opened_on
    }

    CATEGORY {
        int category_id PK
        text name UK
    }

    AUTHOR {
        int author_id PK
        text full_name
        int born_year
    }

    TITLE {
        int title_id PK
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
        int copy_id PK
        int title_id FK
        int branch_id FK
        text barcode UK
        text status
        date acquired_on
    }

    MEMBER {
        int member_id PK
        text card_no UK
        text full_name
        text email UK
        address_t address
        text_array phones
        date joined_on
        text status
    }

    LOAN {
        bigint loan_id PK
        int copy_id FK
        int member_id FK
        date borrowed_on
        date due_on
        date returned_on
    }

    RESERVATION {
        int reservation_id PK
        int member_id FK
        int title_id FK
        timestamptz reserved_at
        text status
    }

    FINE {
        int fine_id PK
        bigint loan_id UK,FK
        numeric amount
        date issued_on
        date paid_on
    }
```

## Key constraints

- One `COPY` can have at most one open `LOAN` at a time.
- One active `RESERVATION` is unique for each member-title pair.
- One `FINE` belongs to at most one `LOAN`.
- `TITLE_AUTHOR` implements the many-to-many relationship between `TITLE` and `AUTHOR`.
