INSERT INTO data_sources (name, source_type, base_url, notes)
VALUES
  ('Manual input', 'manual', NULL, 'Rows added by hand or from n8n forms'),
  ('Website scraper', 'website', NULL, 'Generic website parser'),
  ('App Store', 'app_store', 'https://apps.apple.com', 'Apple App Store data'),
  ('Google Play', 'google_play', 'https://play.google.com', 'Google Play data'),
  ('Product Hunt', 'product_hunt', 'https://www.producthunt.com', 'Product Hunt data')
ON CONFLICT (name) DO NOTHING;

INSERT INTO categories (name)
VALUES
  ('AI'),
  ('Productivity'),
  ('Marketing'),
  ('Sales'),
  ('Analytics'),
  ('Finance'),
  ('Developer Tools'),
  ('Design')
ON CONFLICT (name) DO NOTHING;

INSERT INTO tags (name)
VALUES
  ('competitor'),
  ('lead'),
  ('watchlist'),
  ('pricing-watch'),
  ('feature-watch')
ON CONFLICT (name) DO NOTHING;
