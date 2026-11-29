db = db.getSiblingDB('library');

// Indexes
db.books.createIndex({ isbn: 1 }, { unique: true });
db.books.createIndex({ subjects: 1 });
db.books.createIndex({ category: 1 });
db.books.createIndex({ title: 'text', subjects: 'text' }, { default_language: 'none', language_override: 'text_lang' });
print('--- Q1: point lookup (whole book page, one read)');
printjson(db.books.findOne({ isbn: '9990000000042' }));

print('--- Q2: array filter (multikey index)');
printjson(db.books.find({ subjects: 'databases' }, { _id: 0, title: 1, category: 1 }).limit(5).toArray());

print('--- Q3: AGG avg rating per category');
printjson(db.books.aggregate([
  { $unwind: '$reviews' },
  { $group: { _id: '$category', avg_rating: { $avg: '$reviews.rating' }, n_reviews: { $sum: 1 } } },
  { $sort: { avg_rating: -1 } }, { $limit: 5 }
]).toArray());

print('--- Q4: AGG top 10 books with >= 5 reviews');
printjson(db.books.aggregate([
  { $match: { 'reviews.4': { $exists: true } } },
  { $addFields: { avg_rating: { $avg: '$reviews.rating' }, n_reviews: { $size: '$reviews' } } },
  { $sort: { avg_rating: -1, n_reviews: -1 } }, { $limit: 10 },
  { $project: { _id: 0, isbn: 1, title: 1, avg_rating: 1, n_reviews: 1 } }
]).toArray());

print('--- Q5: AGG reviews per month');
printjson(db.books.aggregate([
  { $unwind: '$reviews' },
  { $group: { _id: { $dateToString: { format: '%Y-%m', date: '$reviews.date' } },
              reviews: { $sum: 1 }, avg_rating: { $avg: '$reviews.rating' } } },
  { $sort: { _id: 1 } }, { $limit: 6 }
]).toArray());

print('--- Q6: most prolific authors');
printjson(db.books.aggregate([
  { $unwind: '$authors' },
  { $group: { _id: '$authors.name', books: { $sum: 1 } } },
  { $sort: { books: -1 } }, { $limit: 10 }
]).toArray());

print('--- Q7: ebook editions under 1000 DA ($elemMatch)');
printjson(db.books.find({ editions: { $elemMatch: { format: 'ebook', price_da: { $lt: 1000 } } } },
                        { _id: 0, title: 1, 'editions.$': 1 }).limit(5).toArray());

print('--- Q8: full-text search');
printjson(db.books.find({ $text: { $search: 'history' } }, { _id: 0, title: 1 }).limit(5).toArray());

print('--- Q9: write, add a review (atomic on one document)');
printjson(db.books.updateOne({ isbn: '9990000000042' },
  { $push: { reviews: { member_id: 42, rating: 5, text: 'Loved it', date: new Date() } } }));

print('--- Q10: explain, index used?');
const ex = db.books.find({ subjects: 'databases' }).explain('executionStats');
printjson({ stage: ex.queryPlanner.winningPlan.inputStage ? ex.queryPlanner.winningPlan.inputStage.stage : ex.queryPlanner.winningPlan.stage,
            nReturned: ex.executionStats.nReturned,
            totalDocsExamined: ex.executionStats.totalDocsExamined,
            ms: ex.executionStats.executionTimeMillis });