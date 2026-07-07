# n8n integration notes

Use the PostgreSQL node in n8n.

Connection values for the local Docker database:

- Host: `localhost`
- Port: `5432`
- Database: `competitor_monitor`
- User: `competitor_admin`
- Password: value from `.env`

If n8n is running in Docker on the same compose network, use host `postgres` instead of `localhost`.

## Common writes

Create or update a company:

```sql
INSERT INTO companies (name, website_url, linkedin_url, country, notes)
VALUES ($1, $2, $3, $4, $5)
ON CONFLICT (name) DO UPDATE SET
  website_url = COALESCE(EXCLUDED.website_url, companies.website_url),
  linkedin_url = COALESCE(EXCLUDED.linkedin_url, companies.linkedin_url),
  country = COALESCE(EXCLUDED.country, companies.country),
  notes = COALESCE(EXCLUDED.notes, companies.notes)
RETURNING id;
```

Create or update an app:

```sql
INSERT INTO apps (
  company_id,
  name,
  slug,
  website_url,
  app_store_url,
  google_play_url,
  product_hunt_url,
  short_description,
  long_description,
  status,
  last_seen_at
)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, COALESCE($10, 'active'), now())
ON CONFLICT (slug) DO UPDATE SET
  company_id = COALESCE(EXCLUDED.company_id, apps.company_id),
  website_url = COALESCE(EXCLUDED.website_url, apps.website_url),
  app_store_url = COALESCE(EXCLUDED.app_store_url, apps.app_store_url),
  google_play_url = COALESCE(EXCLUDED.google_play_url, apps.google_play_url),
  product_hunt_url = COALESCE(EXCLUDED.product_hunt_url, apps.product_hunt_url),
  short_description = COALESCE(EXCLUDED.short_description, apps.short_description),
  long_description = COALESCE(EXCLUDED.long_description, apps.long_description),
  status = EXCLUDED.status,
  last_seen_at = now()
RETURNING id;
```

Store raw source data:

```sql
INSERT INTO app_source_records (
  app_id,
  data_source_id,
  source_app_id,
  source_url,
  raw_payload,
  collected_at
)
VALUES ($1, $2, $3, $4, $5::jsonb, now())
ON CONFLICT (app_id, data_source_id, source_url) DO UPDATE SET
  source_app_id = EXCLUDED.source_app_id,
  raw_payload = EXCLUDED.raw_payload,
  collected_at = now()
RETURNING id;
```

Add a metric:

```sql
INSERT INTO app_metrics (
  app_id,
  metric_name,
  metric_value,
  metric_text,
  source_id,
  measured_at,
  raw_payload
)
VALUES ($1, $2, $3, $4, $5, now(), COALESCE($6::jsonb, '{}'::jsonb))
RETURNING id;
```

Add an observation:

```sql
INSERT INTO observations (
  app_id,
  source_id,
  observation_type,
  title,
  body,
  url,
  importance,
  observed_at,
  raw_payload
)
VALUES ($1, $2, $3, $4, $5, $6, COALESCE($7, 3), now(), COALESCE($8::jsonb, '{}'::jsonb))
RETURNING id;
```

Log an n8n run:

```sql
INSERT INTO n8n_runs (
  workflow_name,
  execution_id,
  status,
  started_at,
  finished_at,
  items_processed,
  error_message,
  metadata
)
VALUES ($1, $2, $3, $4, now(), $5, $6, COALESCE($7::jsonb, '{}'::jsonb))
RETURNING id;
```

## Useful reads

All apps with categories and tags:

```sql
SELECT * FROM app_overview ORDER BY last_seen_at DESC;
```

Latest metrics for one app:

```sql
SELECT metric_name, metric_value, metric_text, measured_at
FROM latest_app_metrics
WHERE app_id = $1
ORDER BY metric_name;
```

Recent changes:

```sql
SELECT a.name, ce.change_type, ce.summary, ce.detected_at
FROM change_events ce
JOIN apps a ON a.id = ce.app_id
ORDER BY ce.detected_at DESC
LIMIT 50;
```
