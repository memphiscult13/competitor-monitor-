# Competitor Monitor Database

SQL database for collecting apps, competitors, sources, metrics, pricing, observations, and change history. The schema is designed to be used from n8n workflows through the PostgreSQL node.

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

## What is inside

- `companies`: companies that own apps.
- `apps`: core app records.
- `categories`, `tags`: flexible grouping.
- `data_sources`: places where data came from.
- `app_source_records`: raw payloads from scrapers, APIs, and manual imports.
- `pricing_plans`: current and historical pricing.
- `app_metrics`: time-series metrics like reviews, rating, traffic, MRR estimates, installs.
- `observations`: notes and findings from workflows.
- `change_events`: detected changes worth reacting to.
- `n8n_runs`: workflow execution log.

## n8n

See [docs/n8n.md](docs/n8n.md) for ready-to-use SQL snippets.

## Main views

- `app_overview`: apps with company, categories, and tags.
- `latest_app_metrics`: latest value for each metric per app.
