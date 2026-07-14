# Competitor Monitor Database

SQL database for collecting factual app data from App Store, Google Play, availability checks, and ranking checks. Manual notes and AI assumptions are stored separately from facts so n8n workflows can reuse the data without mixing evidence and interpretation.

## Source of truth

The source of truth for database structure is now `supabase/migrations`.

- `supabase/migrations/20260707163000_initial_schema.sql`: initial schema.
- `supabase/migrations/20260707164000_seed_data.sql`: seed data.

`db/init` is kept as legacy local Docker bootstrap support because `docker-compose.yml` still mounts it into PostgreSQL on first local startup. Do not edit `db/init` directly for production schema changes; create a new Supabase migration instead.

## Supabase workflow

Use Supabase migrations for shared environments. When Supabase GitHub Integration is connected, migrations committed to the `main` branch are applied by Supabase in timestamp order.

Use the Supabase SQL Editor only for tests, experiments, or one-off inspection. Any schema change that should survive must be committed as a migration under `supabase/migrations`.

## Start locally

1. Copy the environment file:

```bash
cp .env.example .env
```

2. Edit `.env` and change `POSTGRES_PASSWORD`.

3. Start the database:

```bash
docker compose up -d
```

4. Open Adminer:

```text
http://localhost:8080
```

Adminer login:

- System: `PostgreSQL`
- Server: `postgres`
- Username: `competitor_admin`
- Password: value from `.env`
- Database: `competitor_monitor`

## Data model

The schema is split into two layers.

Fact tables:

- `companies`: developer or publisher names that can be read from store metadata.
- `apps`: one current record per app with stable identifiers and availability status.
- `app_snapshots`: metadata facts from App Store or Google Play. This table should contain metadata that was actually returned by a store.
- `app_availability_checks`: availability facts from HTTP/API checks by platform and country.
- `app_rankings`: factual keyword or position checks.
- `app_events`: factual event history only.
- `data_sources`: allowed sources for factual data.
- `n8n_runs`: workflow execution log.

Hypothesis table:

- `app_annotations`: manual or AI-created labels, assumptions, conclusions, risk notes, funnel guesses, owner guesses, ROI guesses, ban explanations, and similar analysis.

Do not put inferred fields such as `funnel`, `mask_type`, `ban_reason`, `risk_score`, `ai_conclusion`, `competitor_owner`, `traffic_source`, `deposits`, `roi`, or `why_lived_longer` into `apps` or `app_snapshots`. Store them in `app_annotations`.

## Lifecycle fields

- `checked_at`: when a specific workflow checked metadata, availability, or ranking.
- `last_seen_at`: latest time the app was factually seen in a store or successful metadata snapshot.
- `last_available_at`: latest time an availability check confirmed the app was available.
- `first_unavailable_at`: first time an availability check confirmed the app was not available.

`checked_at` is evidence collection time. `last_seen_at` and `last_available_at` describe the app lifecycle.

## App events

`app_events.event_type` is intentionally limited to factual events:

- `first_seen`
- `available`
- `not_available`
- `available_again`
- `metadata_changed`
- `ranking_changed`
- `manual_note`

## n8n

See [docs/n8n.md](docs/n8n.md) for ready-to-use SQL snippets.

## Research factors

Use [Research Factors v1](docs/research-factors-v1.md) as the annotation dictionary. Keep factor labels standardized before adding automation or analysis.

## Main views

- `app_overview`: current app card with latest factual snapshot fields.
- `latest_app_snapshots`: latest snapshot per app and source.
- `latest_app_rankings`: latest ranking per app, platform, country, keyword, and device.
- `app_lifecycle_summary`: lifecycle counters for comparing how long apps lived and what changed while they were visible.
