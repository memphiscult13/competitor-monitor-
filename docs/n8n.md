# n8n integration notes

Use the PostgreSQL node in n8n.

## Schema source

The database schema source of truth is `supabase/migrations`.

- `supabase/migrations/20260707163000_initial_schema.sql` creates the schema.
- `supabase/migrations/20260707164000_seed_data.sql` inserts seed data.

`db/init` is legacy local Docker bootstrap support. It remains in the repo because local Docker PostgreSQL uses it on first startup, but production changes should be made through new Supabase migrations.

When Supabase GitHub Integration is connected, Supabase applies migrations from the `main` branch in timestamp order. Use the Supabase SQL Editor only for tests or one-off inspection; do not treat SQL Editor changes as durable project history.

Connection values for the local Docker database:

- Host: `localhost`
- Port: `5432`
- Database: `competitor_monitor`
- User: `competitor_admin`
- Password: value from `.env`

If n8n is running in Docker on the same compose network, use host `postgres` instead of `localhost`.

## Rule of the database

Automatic workflows should write only facts that can be reliably obtained from:

- App Store metadata
- Google Play metadata
- availability checks
- ranking checks

Manual or AI interpretations belong in `app_annotations`, not in `apps` or `app_snapshots`.

Examples of annotation-only values: `funnel`, `mask_type`, `ban_reason`, `risk_score`, `ai_conclusion`, `competitor_owner`, `traffic_source`, `deposits`, `roi`, `why_lived_longer`.

## Time fields

- `checked_at`: when a specific n8n workflow checked a source.
- `last_seen_at`: latest time the app was factually seen in a store or metadata snapshot.
- `last_available_at`: latest time an availability check confirmed the app was available.
- `first_unavailable_at`: first time an availability check confirmed the app was not available.

For idempotent retries, create one `checked_at` value at the start of a workflow run and reuse it in all SQL nodes for that run. Do not call `now()` separately in every retry-sensitive insert.

## Table roles

- `app_snapshots`: metadata facts returned by App Store or Google Play.
- `app_availability_checks`: availability facts from checks by platform and country.
- `app_rankings`: ranking facts by platform, country, keyword, and device.
- `app_events`: factual lifecycle events.
- `app_annotations`: manual or AI hypotheses.

## Common upserts

Create or update a company:

```sql
INSERT INTO companies (name, website_url, country)
VALUES ($1, $2, $3)
ON CONFLICT (name) DO UPDATE SET
  website_url = COALESCE(EXCLUDED.website_url, companies.website_url),
  country = COALESCE(EXCLUDED.country, companies.country)
RETURNING id;
```

Create or update an app:

```sql
INSERT INTO apps (
  company_id,
  name,
  slug,
  app_store_id,
  google_play_package,
  app_store_url,
  google_play_url,
  developer_name,
  developer_url,
  primary_country,
  availability_status,
  first_seen_at,
  last_seen_at,
  last_available_at,
  first_unavailable_at,
  last_checked_at
)
VALUES (
  $1,
  $2,
  $3,
  $4,
  $5,
  $6,
  $7,
  $8,
  $9,
  $10,
  COALESCE($11, 'unknown'),
  COALESCE($12::timestamptz, $16::timestamptz),
  $13::timestamptz,
  $14::timestamptz,
  $15::timestamptz,
  $16::timestamptz
)
ON CONFLICT (slug) DO UPDATE SET
  company_id = COALESCE(EXCLUDED.company_id, apps.company_id),
  app_store_id = COALESCE(EXCLUDED.app_store_id, apps.app_store_id),
  google_play_package = COALESCE(EXCLUDED.google_play_package, apps.google_play_package),
  app_store_url = COALESCE(EXCLUDED.app_store_url, apps.app_store_url),
  google_play_url = COALESCE(EXCLUDED.google_play_url, apps.google_play_url),
  developer_name = COALESCE(EXCLUDED.developer_name, apps.developer_name),
  developer_url = COALESCE(EXCLUDED.developer_url, apps.developer_url),
  primary_country = COALESCE(EXCLUDED.primary_country, apps.primary_country),
  availability_status = EXCLUDED.availability_status,
  last_seen_at = GREATEST(apps.last_seen_at, EXCLUDED.last_seen_at),
  last_available_at = GREATEST(apps.last_available_at, EXCLUDED.last_available_at),
  first_unavailable_at = COALESCE(apps.first_unavailable_at, EXCLUDED.first_unavailable_at),
  last_checked_at = GREATEST(apps.last_checked_at, EXCLUDED.last_checked_at)
RETURNING id;
```

Store an App Store or Google Play metadata snapshot:

```sql
INSERT INTO app_snapshots (
  app_id,
  data_source_id,
  source_app_id,
  source_url,
  name,
  subtitle,
  description,
  developer_name,
  developer_url,
  version,
  release_notes,
  size_bytes,
  minimum_os_version,
  content_rating,
  primary_category,
  categories,
  languages,
  price_amount,
  currency,
  is_free,
  rating_value,
  rating_count,
  review_count,
  installs_text,
  checked_at,
  raw_payload
)
VALUES (
  $1,
  $2,
  $3,
  $4,
  $5,
  $6,
  $7,
  $8,
  $9,
  $10,
  $11,
  $12,
  $13,
  $14,
  $15,
  COALESCE($16::text[], '{}'),
  COALESCE($17::text[], '{}'),
  $18,
  $19,
  $20,
  $21,
  $22,
  $23,
  $24,
  $25::timestamptz,
  COALESCE($26::jsonb, '{}'::jsonb)
)
ON CONFLICT (app_id, data_source_id, source_app_id, checked_at) DO UPDATE SET
  source_url = EXCLUDED.source_url,
  name = EXCLUDED.name,
  subtitle = EXCLUDED.subtitle,
  description = EXCLUDED.description,
  developer_name = EXCLUDED.developer_name,
  developer_url = EXCLUDED.developer_url,
  version = EXCLUDED.version,
  release_notes = EXCLUDED.release_notes,
  size_bytes = EXCLUDED.size_bytes,
  minimum_os_version = EXCLUDED.minimum_os_version,
  content_rating = EXCLUDED.content_rating,
  primary_category = EXCLUDED.primary_category,
  categories = EXCLUDED.categories,
  languages = EXCLUDED.languages,
  price_amount = EXCLUDED.price_amount,
  currency = EXCLUDED.currency,
  is_free = EXCLUDED.is_free,
  rating_value = EXCLUDED.rating_value,
  rating_count = EXCLUDED.rating_count,
  review_count = EXCLUDED.review_count,
  installs_text = EXCLUDED.installs_text,
  raw_payload = EXCLUDED.raw_payload
RETURNING id;
```

After storing a metadata snapshot, update lifecycle fields:

```sql
UPDATE apps
SET
  last_seen_at = GREATEST(last_seen_at, $2::timestamptz),
  last_checked_at = GREATEST(last_checked_at, $2::timestamptz)
WHERE id = $1
RETURNING id;
```

Store an availability check:

```sql
INSERT INTO app_availability_checks (
  app_id,
  data_source_id,
  platform,
  country,
  status_code,
  is_available,
  checked_url,
  checked_at,
  raw_payload
)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8::timestamptz, COALESCE($9::jsonb, '{}'::jsonb))
ON CONFLICT (app_id, platform, country, checked_at) DO UPDATE SET
  data_source_id = EXCLUDED.data_source_id,
  status_code = EXCLUDED.status_code,
  is_available = EXCLUDED.is_available,
  checked_url = EXCLUDED.checked_url,
  raw_payload = EXCLUDED.raw_payload
RETURNING id;
```

After storing availability, update the app lifecycle:

```sql
UPDATE apps
SET
  availability_status = CASE WHEN $2::boolean THEN 'available' ELSE 'not_available' END,
  last_checked_at = GREATEST(last_checked_at, $3::timestamptz),
  last_available_at = CASE
    WHEN $2::boolean THEN GREATEST(last_available_at, $3::timestamptz)
    ELSE last_available_at
  END,
  last_seen_at = CASE
    WHEN $2::boolean THEN GREATEST(last_seen_at, $3::timestamptz)
    ELSE last_seen_at
  END,
  first_unavailable_at = CASE
    WHEN NOT $2::boolean THEN COALESCE(first_unavailable_at, $3::timestamptz)
    ELSE first_unavailable_at
  END
WHERE id = $1
RETURNING id;
```

Store a ranking check:

```sql
INSERT INTO app_rankings (
  app_id,
  data_source_id,
  platform,
  country,
  keyword,
  position,
  device,
  checked_at,
  raw_payload
)
VALUES ($1, $2, $3, $4, $5, $6, $7, $8::timestamptz, COALESCE($9::jsonb, '{}'::jsonb))
ON CONFLICT (app_id, platform, country, keyword, device, checked_at) DO UPDATE SET
  data_source_id = EXCLUDED.data_source_id,
  position = EXCLUDED.position,
  raw_payload = EXCLUDED.raw_payload
RETURNING id;
```

Add a factual event:

```sql
INSERT INTO app_events (
  app_id,
  event_type,
  data_source_id,
  event_at,
  previous_value,
  new_value,
  comment
)
VALUES ($1, $2, $3, $4::timestamptz, $5::jsonb, $6::jsonb, $7)
ON CONFLICT DO NOTHING
RETURNING id;
```

Allowed `event_type` values:

- `first_seen`
- `available`
- `not_available`
- `available_again`
- `metadata_changed`
- `ranking_changed`
- `manual_note`

Add a manual or AI annotation:

```sql
INSERT INTO app_annotations (
  app_id,
  annotation_type,
  value,
  confidence,
  created_by,
  comment
)
VALUES ($1, $2, $3::jsonb, $4, $5, $6)
RETURNING id;
```

Examples:

```sql
INSERT INTO app_annotations (
  app_id,
  annotation_type,
  value,
  confidence,
  created_by,
  comment
)
VALUES (
  $1,
  'risk_score',
  '{"score": 0.72}'::jsonb,
  0.65,
  'ai',
  'Based on observed metadata changes and availability history.'
);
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
VALUES ($1, $2, $3, $4::timestamptz, $5::timestamptz, $6, $7, COALESCE($8::jsonb, '{}'::jsonb))
ON CONFLICT (execution_id) DO UPDATE SET
  workflow_name = EXCLUDED.workflow_name,
  status = EXCLUDED.status,
  finished_at = EXCLUDED.finished_at,
  items_processed = EXCLUDED.items_processed,
  error_message = EXCLUDED.error_message,
  metadata = EXCLUDED.metadata
RETURNING id;
```

## Useful reads

All apps with latest factual snapshot fields:

```sql
SELECT * FROM app_overview ORDER BY last_checked_at DESC NULLS LAST;
```

Lifecycle summary:

```sql
SELECT *
FROM app_lifecycle_summary
ORDER BY lifetime_days DESC NULLS LAST;
```

Latest store snapshots for one app:

```sql
SELECT *
FROM latest_app_snapshots
WHERE app_id = $1
ORDER BY checked_at DESC;
```

Latest rankings for one app:

```sql
SELECT platform, country, keyword, device, position, checked_at
FROM latest_app_rankings
WHERE app_id = $1
ORDER BY checked_at DESC;
```

Recent factual events:

```sql
SELECT a.name, e.event_type, e.comment, e.event_at
FROM app_events e
JOIN apps a ON a.id = e.app_id
ORDER BY e.event_at DESC
LIMIT 50;
```

Latest annotations:

```sql
SELECT a.name, an.annotation_type, an.value, an.confidence, an.created_by, an.created_at
FROM app_annotations an
JOIN apps a ON a.id = an.app_id
ORDER BY an.created_at DESC
LIMIT 50;
```
