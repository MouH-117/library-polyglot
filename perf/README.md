# # Component C: Performance study

This component loads and tunes the PostgreSQL library database.

## Clean rebuild and volume generation

```bash
docker compose --profile sql down -v
docker compose --profile sql up -d
docker compose --profile sql ps
```

Wait until `advdb-postgres` reports `healthy`. The init scripts create approximately:

- 50,000 titles
- 60,000 copies
- 5,000 members
- 500,000 returned loans and 2,000 open loans

## Before tuning

Warm up once, then keep the second run:

```bash
docker exec -i advdb-postgres psql -U student -d advdb < perf/queries.sql
docker exec -i advdb-postgres psql -U student -d advdb < perf/queries.sql > perf/results_before.txt
```

## Apply indexes

```bash
docker exec -i advdb-postgres psql -U student -d advdb -v ON_ERROR_STOP=1 < perf/02_indexes.sql
```

## After tuning

Warm up once, then keep the second run:

```bash
docker exec -i advdb-postgres psql -U student -d advdb < perf/queries.sql
docker exec -i advdb-postgres psql -U student -d advdb < perf/queries.sql > perf/results_after.txt
```

The before/after table is in `before_after.md`.

## Reset and repeat

```bash
docker exec -i advdb-postgres psql -U student -d advdb -v ON_ERROR_STOP=1 < perf/99_drop_indexes.sql
```

## Write benchmark

Run once before the indexes and once after applying them:

```bash
docker exec -i advdb-postgres psql -U student -d advdb < perf/03_write_benchmark.sql
```

The benchmark inserts 100,000 loans in a transaction and rolls it back.
