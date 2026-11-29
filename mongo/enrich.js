db = db.getSiblingDB('library');
const publishers = ['Editions A', 'Editions B', 'Editions C', 'Editions D'];
const formats = ['hardcover', 'paperback', 'ebook'];
const pick = arr => arr[Math.floor(Math.random() * arr.length)];
let ops = [];
db.books.find({}, { published_year: 1 }).forEach(doc => {
  const baseYear = doc.published_year || 2000;
  const editions = [];
  const nEd = 1 + Math.floor(Math.random() * 3);
  for (let i = 0; i < nEd; i++) {
    editions.push({ edition: i + 1, year: baseYear + i * 5, publisher: pick(publishers),
                    format: pick(formats), price_da: 500 + Math.floor(Math.random() * 2500) });
  }
  const reviews = [];
  const nRev = Math.floor(Math.random() * 9);
  for (let i = 0; i < nRev; i++) {
    reviews.push({ member_id: 1 + Math.floor(Math.random() * 5000),
                   rating: 1 + Math.floor(Math.random() * 5), text: 'Review ' + (i + 1),
                   date: new Date(2024, 0, 1 + Math.floor(Math.random() * 600)) });
  }
  ops.push({ updateOne: { filter: { _id: doc._id }, update: { $set: { editions, reviews } } } });
  if (ops.length === 1000) { db.books.bulkWrite(ops); ops = []; }
});
if (ops.length) db.books.bulkWrite(ops);
print('enrich done');