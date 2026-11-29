# Polyglot Persistence Capstone - Library Network

## Start PostgreSQL

```bash
docker compose --profile sql down -v
docker compose --profile sql up -d
docker compose --profile sql ps
```

Wait until the PostgreSQL service reports `healthy`.

## Component C performance study

The clean rebuild executes `postgres/initdb/09_volume.sql` and loads the test volume.
Run a warm-up and then capture the before output:

```bash
docker exec -i advdb-postgres psql -U student -d advdb < perf/queries.sql
docker exec -i advdb-postgres psql -U student -d advdb < perf/queries.sql > perf/results_before.txt
```

Apply the indexes:

```bash
docker exec -i advdb-postgres psql -U student -d advdb -v ON_ERROR_STOP=1 < perf/02_indexes.sql
```

Warm up and capture the after output:

```bash
docker exec -i advdb-postgres psql -U student -d advdb < perf/queries.sql
docker exec -i advdb-postgres psql -U student -d advdb < perf/queries.sql > perf/results_after.txt
```

To reset the study:

```bash
docker exec -i advdb-postgres psql -U student -d advdb -v ON_ERROR_STOP=1 < perf/99_drop_indexes.sql
```

Record the output in `perf/before_after.md`. Details and slide structure are in `docs/component_c_performance.md`
and `docs/component_c_slides.md`.

## Component B: MongoDB (book catalog)

```bash
docker compose --profile sql --profile doc down -v
docker compose --profile sql --profile doc up -d
# wait until advdb-postgres is healthy (the volume load takes 1-3 minutes)
docker exec -i advdb-postgres psql -U student -d advdb -At < mongo/export_titles.sql > mongo/titles.ndjson
docker exec -i advdb-mongo mongoimport -u student -p student --authenticationDatabase admin --db library --collection books --drop < mongo/titles.ndjson
docker exec -i advdb-mongo mongosh -u student -p student --authenticationDatabase admin --quiet < mongo/enrich.js
docker exec -i advdb-mongo mongosh -u student -p student --authenticationDatabase admin --quiet < mongo/queries.js
```