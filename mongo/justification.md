# Justification: why MongoDB for the book catalog

**Access pattern.** The most frequent read is the book detail page: for one ISBN, show the book's details, authors, category, subjects, all editions and all reviews. It is read-heavy, always by ISBN, and always needs the whole object.

**Why MongoDB.** Each book is one self-contained document, so the page is one indexed read (`findOne({isbn})`) with no join. Editions and reviews are nested arrays that only make sense inside their book, and their fields can vary per book. The aggregation pipeline handles review analytics (average rating per category, reviews per month, top-rated books) directly on the embedded arrays.

**What PostgreSQL would lose.** The same page would need two new tables (`edition`, `review`) and a join over `title`, `title_author`, `author`, `category`, `edition` and `review`, which is 5 joins for one page, then re-assembly of the rows into one object. PostgreSQL stays better for loans, copies, members and fines because they need foreign keys, constraints and transactions.

**Honest trade-offs.** MongoDB has no foreign keys, so `member_id` in reviews is not enforced. Author data is duplicated, so renaming an author means re-running the export and import. The two stores are only eventually consistent.

# Justification: why MongoDB for the book catalog

**Access pattern.** The most frequent read is the book detail page: for one ISBN, show the book's details, authors, category, subjects, all editions and all reviews. It is read-heavy, always by ISBN, and always needs the whole object.

**Why MongoDB.** Each book is one self-contained document, so the page is one indexed read (`findOne({isbn})`) with no join. Editions and reviews are nested arrays that only make sense inside their book, and their fields can vary per book. The aggregation pipeline handles review analytics (average rating per category, reviews per month, top-rated books) directly on the embedded arrays.

**What PostgreSQL would lose.** The same page would need two new tables (`edition`, `review`) and a join over `title`, `title_author`, `author`, `category`, `edition` and `review`, which is 5 joins for one page, then re-assembly of the rows into one object. PostgreSQL stays better for loans, copies, members and fines because they need foreign keys, constraints and transactions.

**Honest trade-offs.** MongoDB has no foreign keys, so `member_id` in reviews is not enforced. Author data is duplicated, so renaming an author means re-running the export and import. The two stores are only eventually consistent.