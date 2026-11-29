# Component B: MongoDB (book catalog)

## 1. Slice and engine
The book catalog (title, authors, category, subjects, editions, reviews) is moved to MongoDB. Loans, copies, members and fines stay in PostgreSQL because they need foreign keys, constraints and transactions.

## 2. Native model
One collection `books`, one document per book (50,000 documents), with embedded `authors`, `editions` and `reviews`. See `mongo/model.md` for an example document.

## 3. Data pipeline
1. `mongo/export_titles.sql` builds one JSON document per book from PostgreSQL (`title`, `author`, `title_author`, `category`).
2. `mongoimport` loads the 50,000 documents.
3. `mongo/enrich.js` adds 1 to 3 editions and 0 to 8 reviews per book (PostgreSQL has no such tables). Review `member_id` values (1 to 5000) match the PostgreSQL `member` table.

## 4. Indexes
Unique on `isbn`; multikey on `subjects`; on `category`; text on `title` and `subjects`. The text index sets `language_override` to a dummy field because our `language` field contains `ar`, which MongoDB's text engine does not support.

## 5. Queries (`mongo/queries.js`)
| # | Query | Type |
|---|---|---|
| Q1 | Whole book page by ISBN | point lookup |
| Q2 | Books with subject `databases` | multikey index |
| Q3 | Average rating per category | aggregation (`$unwind`, `$group`) |
| Q4 | Top 10 books with at least 5 reviews | aggregation (`$match`, `$addFields`) |
| Q5 | Reviews per month | aggregation (`$dateToString`) |
| Q6 | Most prolific authors | aggregation |
| Q7 | Ebook editions under 1000 DA | `$elemMatch` |
| Q8 | Full-text search | text index |
| Q9 | Add a review to one book | atomic single-document write |
| Q10 | `explain` on the subject filter | `IXSCAN`, 3,658 docs examined for 3,658 returned, 7 ms |

## 6. Justification
See `mongo/justification.md`: one indexed read replaces a 5-join query; the trade-off is no foreign keys, duplicated author data and eventual consistency with PostgreSQL.

## 7. Reflection
With more time: store reviews in their own collection if they grew unbounded, add a script that re-syncs author changes from PostgreSQL, and add schema validation (`$jsonSchema`) on `books`.