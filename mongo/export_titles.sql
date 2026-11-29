SELECT json_build_object(
  'isbn', t.isbn,
  'title', t.name,
  'language', t.language,
  'pages', t.pages,
  'published_year', t.published_year,
  'category', c.name,
  'subjects', t.keywords,
  'authors', (SELECT coalesce(json_agg(json_build_object('name', a.full_name, 'born_year', a.born_year)), '[]'::json)
              FROM title_author ta JOIN author a ON a.author_id = ta.author_id
              WHERE ta.title_id = t.title_id)
)
FROM title t JOIN category c ON c.category_id = t.category_id;
