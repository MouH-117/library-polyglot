# MongoDB model: `books` collection (database `library`)

One document per book. It is built from PostgreSQL (`title`, `author`, `title_author`, `category`) and enriched with `editions` and `reviews`, which PostgreSQL does not hold.

```json
{
  "isbn": "9990000000042",
  "title": "Book 42",
  "language": "fr",
  "pages": 317,
  "published_year": 1961,
  "category": "Category 31",
  "subjects": ["politics", "art", "algeria"],
  "authors": [{ "name": "Author 2884", "born_year": 1967 }],
  "editions": [{ "edition": 1, "year": 1961, "publisher": "Editions A", "format": "hardcover", "price_da": 714 }],
  "reviews": [{ "member_id": 2690, "rating": 5, "text": "Review 1", "date": "2024-01-23T00:00:00Z" }]
}
```

## Design choices
- **Authors embedded** (copied from PostgreSQL): a book page needs no join. Cost: duplication if an author is renamed.
- **Editions and reviews embedded**: they belong to one book and are always read with it. Bounded size (0 to 8 reviews, 1 to 3 editions). If reviews grew unbounded, they would move to their own collection.
- **`member_id` in reviews** is a plain number pointing to PostgreSQL `member`. No cross-engine foreign key, so integrity is the application's job.
- **Not in MongoDB**: copies, loans, fines, members. They are transactional and need constraints, so they stay in PostgreSQL.
- **Indexes**: unique on `isbn`, multikey on `subjects`, on `category`, text on `title` and `subjects`.