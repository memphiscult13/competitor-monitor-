CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE companies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE,
  website_url text,
  linkedin_url text,
  country text,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE apps (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid REFERENCES companies(id) ON DELETE SET NULL,
  name text NOT NULL,
  slug text NOT NULL UNIQUE,
  website_url text,
  app_store_url text,
  google_play_url text,
  product_hunt_url text,
  short_description text,
  long_description text,
  status text NOT NULL DEFAULT 'active',
  first_seen_at timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT apps_status_check CHECK (status IN ('active', 'inactive', 'watchlist', 'archived'))
);

CREATE TABLE categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE app_categories (
  app_id uuid NOT NULL REFERENCES apps(id) ON DELETE CASCADE,
  category_id uuid NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
  PRIMARY KEY (app_id, category_id)
);

CREATE TABLE tags (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE app_tags (
  app_id uuid NOT NULL REFERENCES apps(id) ON DELETE CASCADE,
  tag_id uuid NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
  PRIMARY KEY (app_id, tag_id)
);

CREATE TABLE data_sources (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL UNIQUE,
  source_type text NOT NULL,
  base_url text,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT data_sources_source_type_check CHECK (
    source_type IN ('website', 'app_store', 'google_play', 'product_hunt', 'linkedin', 'manual', 'api', 'other')
  )
);

CREATE TABLE app_source_records (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  app_id uuid NOT NULL REFERENCES apps(id) ON DELETE CASCADE,
  data_source_id uuid NOT NULL REFERENCES data_sources(id) ON DELETE RESTRICT,
  source_app_id text,
  source_url text,
  raw_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  collected_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (app_id, data_source_id, source_url)
);

CREATE TABLE pricing_plans (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  app_id uuid NOT NULL REFERENCES apps(id) ON DELETE CASCADE,
  plan_name text NOT NULL,
  price_amount numeric(12, 2),
  currency char(3),
  billing_period text,
  seats_included integer,
  features jsonb NOT NULL DEFAULT '[]'::jsonb,
  source_url text,
  valid_from timestamptz NOT NULL DEFAULT now(),
  valid_to timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT pricing_plans_billing_period_check CHECK (
    billing_period IS NULL OR billing_period IN ('one_time', 'monthly', 'yearly', 'usage_based', 'custom')
  )
);

CREATE TABLE app_metrics (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  app_id uuid NOT NULL REFERENCES apps(id) ON DELETE CASCADE,
  metric_name text NOT NULL,
  metric_value numeric(18, 4),
  metric_text text,
  source_id uuid REFERENCES data_sources(id) ON DELETE SET NULL,
  measured_at timestamptz NOT NULL DEFAULT now(),
  raw_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  CONSTRAINT app_metrics_value_or_text_check CHECK (metric_value IS NOT NULL OR metric_text IS NOT NULL)
);

CREATE TABLE observations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  app_id uuid NOT NULL REFERENCES apps(id) ON DELETE CASCADE,
  source_id uuid REFERENCES data_sources(id) ON DELETE SET NULL,
  observation_type text NOT NULL,
  title text NOT NULL,
  body text,
  url text,
  importance smallint NOT NULL DEFAULT 3,
  observed_at timestamptz NOT NULL DEFAULT now(),
  raw_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT observations_importance_check CHECK (importance BETWEEN 1 AND 5),
  CONSTRAINT observations_type_check CHECK (
    observation_type IN ('feature', 'pricing', 'positioning', 'launch', 'content', 'review', 'traffic', 'seo', 'ad', 'manual', 'other')
  )
);

CREATE TABLE change_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  app_id uuid NOT NULL REFERENCES apps(id) ON DELETE CASCADE,
  related_observation_id uuid REFERENCES observations(id) ON DELETE SET NULL,
  change_type text NOT NULL,
  field_name text,
  old_value jsonb,
  new_value jsonb,
  summary text NOT NULL,
  detected_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT change_events_type_check CHECK (
    change_type IN ('new_app', 'profile_update', 'pricing_change', 'feature_change', 'metric_change', 'status_change', 'other')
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
  CONSTRAINT n8n_runs_status_check CHECK (status IN ('success', 'failed', 'partial', 'running'))
);

CREATE INDEX idx_apps_company_id ON apps(company_id);
CREATE INDEX idx_apps_status ON apps(status);
CREATE INDEX idx_apps_last_seen_at ON apps(last_seen_at DESC);
CREATE INDEX idx_app_source_records_app_id ON app_source_records(app_id);
CREATE INDEX idx_app_source_records_payload ON app_source_records USING gin(raw_payload);
CREATE INDEX idx_pricing_plans_app_id ON pricing_plans(app_id);
CREATE INDEX idx_app_metrics_app_metric_time ON app_metrics(app_id, metric_name, measured_at DESC);
CREATE INDEX idx_observations_app_time ON observations(app_id, observed_at DESC);
CREATE INDEX idx_observations_type ON observations(observation_type);
CREATE INDEX idx_change_events_app_time ON change_events(app_id, detected_at DESC);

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
  a.website_url,
  a.status,
  a.short_description,
  a.first_seen_at,
  a.last_seen_at,
  COALESCE(array_agg(DISTINCT cat.name) FILTER (WHERE cat.name IS NOT NULL), '{}') AS categories,
  COALESCE(array_agg(DISTINCT t.name) FILTER (WHERE t.name IS NOT NULL), '{}') AS tags
FROM apps a
LEFT JOIN companies c ON c.id = a.company_id
LEFT JOIN app_categories ac ON ac.app_id = a.id
LEFT JOIN categories cat ON cat.id = ac.category_id
LEFT JOIN app_tags at ON at.app_id = a.id
LEFT JOIN tags t ON t.id = at.tag_id
GROUP BY a.id, c.name;

CREATE VIEW latest_app_metrics AS
SELECT DISTINCT ON (app_id, metric_name)
  app_id,
  metric_name,
  metric_value,
  metric_text,
  measured_at,
  source_id,
  raw_payload
FROM app_metrics
ORDER BY app_id, metric_name, measured_at DESC;
