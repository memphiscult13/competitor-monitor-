CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE companies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE,
  website_url text,
  country text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE apps (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid REFERENCES companies(id) ON DELETE SET NULL,
  name text NOT NULL,
  slug text NOT NULL UNIQUE,
  app_store_id text UNIQUE,
  google_play_package text UNIQUE,
  app_store_url text,
  google_play_url text,
  developer_name text,
  developer_url text,
  primary_country text,
  availability_status text NOT NULL DEFAULT 'unknown',
  first_seen_at timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz,
  last_available_at timestamptz,
  first_unavailable_at timestamptz,
  last_checked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT apps_availability_status_check CHECK (
    availability_status IN ('unknown', 'available', 'not_available')
  ),
  CONSTRAINT apps_external_id_check CHECK (
    app_store_id IS NOT NULL OR google_play_package IS NOT NULL
  )
);

CREATE TABLE data_sources (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE,
  source_type text NOT NULL,
  base_url text,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT data_sources_source_type_check CHECK (
    source_type IN ('app_store', 'google_play', 'availability_check', 'ranking_check', 'manual', 'n8n')
  )
);

CREATE TABLE app_snapshots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  app_id uuid NOT NULL REFERENCES apps(id) ON DELETE CASCADE,
  data_source_id uuid NOT NULL REFERENCES data_sources(id) ON DELETE RESTRICT,
  source_app_id text,
  source_url text,
  name text,
  subtitle text,
  description text,
  developer_name text,
  developer_url text,
  version text,
  release_notes text,
  size_bytes bigint,
  minimum_os_version text,
  content_rating text,
  primary_category text,
  categories text[] NOT NULL DEFAULT '{}',
  languages text[] NOT NULL DEFAULT '{}',
  price_amount numeric(12, 2),
  currency char(3),
  is_free boolean,
  rating_value numeric(3, 2),
  rating_count integer,
  review_count integer,
  installs_text text,
  checked_at timestamptz NOT NULL DEFAULT now(),
  raw_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT app_snapshots_unique_snapshot UNIQUE NULLS NOT DISTINCT (
    app_id,
    data_source_id,
    source_app_id,
    checked_at
  )
);

CREATE TABLE app_availability_checks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  app_id uuid NOT NULL REFERENCES apps(id) ON DELETE CASCADE,
  data_source_id uuid NOT NULL REFERENCES data_sources(id) ON DELETE RESTRICT,
  platform text NOT NULL,
  country text,
  status_code integer,
  is_available boolean NOT NULL,
  checked_url text,
  checked_at timestamptz NOT NULL DEFAULT now(),
  raw_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  CONSTRAINT app_availability_checks_platform_check CHECK (
    platform IN ('app_store', 'google_play')
  ),
  CONSTRAINT app_availability_checks_unique_check UNIQUE NULLS NOT DISTINCT (
    app_id,
    platform,
    country,
    checked_at
  )
);

CREATE TABLE app_rankings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  app_id uuid NOT NULL REFERENCES apps(id) ON DELETE CASCADE,
  data_source_id uuid NOT NULL REFERENCES data_sources(id) ON DELETE RESTRICT,
  platform text NOT NULL,
  country text NOT NULL,
  keyword text NOT NULL,
  position integer,
  device text,
  checked_at timestamptz NOT NULL DEFAULT now(),
  raw_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  CONSTRAINT app_rankings_platform_check CHECK (
    platform IN ('app_store', 'google_play')
  ),
  CONSTRAINT app_rankings_position_check CHECK (
    position IS NULL OR position > 0
  ),
  CONSTRAINT app_rankings_unique_check UNIQUE NULLS NOT DISTINCT (
    app_id,
    platform,
    country,
    keyword,
    device,
    checked_at
  )
);

CREATE TABLE app_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  app_id uuid NOT NULL REFERENCES apps(id) ON DELETE CASCADE,
  event_type text NOT NULL,
  data_source_id uuid REFERENCES data_sources(id) ON DELETE SET NULL,
  event_at timestamptz NOT NULL DEFAULT now(),
  previous_value jsonb,
  new_value jsonb,
  comment text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT app_events_type_check CHECK (
    event_type IN (
      'first_seen',
      'available',
      'not_available',
      'available_again',
      'metadata_changed',
      'ranking_changed',
      'manual_note'
    )
  )
);

CREATE TABLE app_annotations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  app_id uuid NOT NULL REFERENCES apps(id) ON DELETE CASCADE,
  annotation_type text NOT NULL,
  value jsonb NOT NULL,
  confidence numeric(4, 3),
  created_by text NOT NULL,
  comment text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT app_annotations_confidence_check CHECK (
    confidence IS NULL OR (confidence >= 0 AND confidence <= 1)
  )
);

CREATE TABLE n8n_runs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workflow_name text NOT NULL,
  execution_id text,
  status text NOT NULL DEFAULT 'success',
  started_at timestamptz NOT NULL DEFAULT now(),
  finished_at timestamptz,
  items_processed integer NOT NULL DEFAULT 0,
  error_message text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  CONSTRAINT n8n_runs_status_check CHECK (status IN ('success', 'failed', 'partial', 'running')),
  CONSTRAINT n8n_runs_execution_id_unique UNIQUE (execution_id)
);

CREATE INDEX idx_apps_company_id ON apps(company_id);
CREATE INDEX idx_apps_availability_status ON apps(availability_status);
CREATE INDEX idx_apps_last_checked_at ON apps(last_checked_at DESC);
CREATE INDEX idx_apps_last_seen_at ON apps(last_seen_at DESC);
CREATE INDEX idx_apps_last_available_at ON apps(last_available_at DESC);
CREATE INDEX idx_app_snapshots_app_checked ON app_snapshots(app_id, checked_at DESC);
CREATE INDEX idx_app_snapshots_source ON app_snapshots(data_source_id);
CREATE INDEX idx_app_snapshots_payload ON app_snapshots USING gin(raw_payload);
CREATE INDEX idx_app_availability_checks_app_time ON app_availability_checks(app_id, checked_at DESC);
CREATE INDEX idx_app_availability_checks_platform_country_time ON app_availability_checks(platform, country, checked_at DESC);
CREATE INDEX idx_app_rankings_app_keyword_time ON app_rankings(app_id, keyword, country, checked_at DESC);
CREATE INDEX idx_app_rankings_platform_country_keyword_time ON app_rankings(platform, country, keyword, checked_at DESC);
CREATE INDEX idx_app_events_app_time ON app_events(app_id, event_at DESC);
CREATE INDEX idx_app_events_type ON app_events(event_type);
CREATE INDEX idx_app_events_type_time ON app_events(event_type, event_at DESC);
CREATE UNIQUE INDEX idx_app_events_first_seen_once ON app_events(app_id) WHERE event_type = 'first_seen';
CREATE INDEX idx_app_annotations_app_type ON app_annotations(app_id, annotation_type);
CREATE INDEX idx_app_annotations_type_time ON app_annotations(annotation_type, created_at DESC);
CREATE INDEX idx_app_annotations_value ON app_annotations USING gin(value);

CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS trigger AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_companies_updated_at
BEFORE UPDATE ON companies
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_apps_updated_at
BEFORE UPDATE ON apps
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE VIEW app_overview AS
SELECT
  a.id,
  a.name,
  a.slug,
  c.name AS company_name,
  a.app_store_id,
  a.google_play_package,
  a.app_store_url,
  a.google_play_url,
  a.developer_name,
  a.primary_country,
  a.availability_status,
  a.first_seen_at,
  a.last_seen_at,
  a.last_available_at,
  a.first_unavailable_at,
  a.last_checked_at,
  latest.primary_category,
  latest.categories,
  latest.rating_value,
  latest.rating_count,
  latest.review_count,
  latest.installs_text
FROM apps a
LEFT JOIN companies c ON c.id = a.company_id
LEFT JOIN LATERAL (
  SELECT
    s.primary_category,
    s.categories,
    s.rating_value,
    s.rating_count,
    s.review_count,
    s.installs_text
  FROM app_snapshots s
  WHERE s.app_id = a.id
  ORDER BY s.checked_at DESC
  LIMIT 1
) latest ON true;

CREATE VIEW latest_app_snapshots AS
SELECT DISTINCT ON (app_id, data_source_id)
  *
FROM app_snapshots
ORDER BY app_id, data_source_id, checked_at DESC;

CREATE VIEW latest_app_rankings AS
SELECT DISTINCT ON (app_id, platform, country, keyword, device)
  *
FROM app_rankings
ORDER BY app_id, platform, country, keyword, device, checked_at DESC;

CREATE VIEW app_lifecycle_summary AS
SELECT
  a.id AS app_id,
  a.first_seen_at,
  a.last_seen_at,
  a.last_available_at,
  a.first_unavailable_at,
  CASE
    WHEN a.last_seen_at IS NULL THEN NULL
    ELSE ROUND((EXTRACT(EPOCH FROM (a.last_seen_at - a.first_seen_at)) / 86400.0)::numeric, 2)
  END AS lifetime_days,
  COUNT(DISTINCT e.id) FILTER (WHERE e.event_type = 'not_available') AS unavailable_count,
  COUNT(DISTINCT e.id) FILTER (WHERE e.event_type = 'available_again') AS available_again_count,
  COUNT(DISTINCT e.id) FILTER (WHERE e.event_type = 'metadata_changed') AS metadata_change_count,
  COUNT(DISTINCT e.id) FILTER (WHERE e.event_type = 'ranking_changed') AS ranking_change_count,
  COUNT(DISTINCT an.id) AS annotation_count
FROM apps a
LEFT JOIN app_events e ON e.app_id = a.id
LEFT JOIN app_annotations an ON an.app_id = a.id
GROUP BY
  a.id,
  a.first_seen_at,
  a.last_seen_at,
  a.last_available_at,
  a.first_unavailable_at;
