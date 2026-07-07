INSERT INTO data_sources (name, source_type, base_url, notes)
VALUES
  ('App Store', 'app_store', 'https://apps.apple.com', 'Apple App Store metadata'),
  ('Google Play', 'google_play', 'https://play.google.com', 'Google Play metadata'),
  ('Availability check', 'availability_check', NULL, 'HTTP or API availability checks'),
  ('Ranking check', 'ranking_check', NULL, 'Keyword and category position checks'),
  ('Manual note', 'manual', NULL, 'Human-entered notes and corrections'),
  ('n8n workflow', 'n8n', NULL, 'Internal workflow execution source')
ON CONFLICT (name) DO NOTHING;
