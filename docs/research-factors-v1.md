# Research Factors v1

This document defines the first research dictionary for App Store survival analysis.

The goal is to keep manual work low, avoid paid APIs by default, and collect only factors that can support a decision later. Do not add a factor because it is easy to collect. Add it only when there is a clear hypothesis about app lifetime.

## Operating rules

- No new tables for research factors until `app_annotations` creates real pain.
- No paid APIs for v1 unless a factor cannot be collected or reviewed cheaply.
- Keep the factor set small. The v1 limit is 8 factors.
- Use only allowed values from this document.
- Store factors in `app_annotations`.
- Use `annotation_type` exactly as written here.
- Store `value` as JSON in the shape `{"value": ...}`.
- Use `confidence` for AI or uncertain manual labels. Use `1.0` only when the label is directly verified.
- Keep `comment` short and factual.

## Storage format

Text factor:

```json
{"value": "guide"}
```

Numeric factor:

```json
{"value": 3}
```

Recommended metadata:

- `created_by = 'manual'` for human review.
- `created_by = 'ai'` for AI-assisted labeling.
- `created_by = 'n8n'` for deterministic workflow-generated factors.

## Factors

### 1. mask_type

What kind of surface the app uses to present itself.

Allowed values:

- `guide`
- `companion`
- `diary`
- `tracker`
- `utility`
- `other`

Decision use: compare which positioning masks survive longer.

### 2. title_type

How directly the title uses brand or generic wording.

Allowed values:

- `brand`
- `generic`
- `mixed`

Examples:

- `Bet365 Guide` -> `brand`
- `Montreal Companion` -> `generic`
- `Montreal Bet Guide` -> `mixed`

Decision use: compare whether brand-like titles die faster than generic or mixed titles.

### 3. icon_style

High-level icon presentation. Do not store color as a v1 factor.

Allowed values:

- `minimal`
- `photo`
- `illustration`
- `logo`
- `text_heavy`

Decision use: compare whether obvious logo/text-heavy icons correlate with shorter lifetime.

### 4. screenshots_style

How screenshots present the product.

Allowed values:

- `app_ui`
- `marketing`
- `mixed`

Decision use: compare whether screenshots that look like real app UI survive longer than marketing-heavy screenshots.

### 5. gambling_visibility

How obvious the gambling theme is from title, icon, screenshots, and metadata.

Allowed values:

- `low`
- `medium`
- `high`

Decision use: compare whether explicit gambling visibility correlates with takedown speed.

### 6. first_update

Automatic factor. Number of days between `first_seen_at` and the first observed metadata/version update.

Allowed values:

- `0`
- `3`
- `7`
- `14`
- `999`

Use `999` when no update was observed before the app became unavailable or before analysis cutoff.

Decision use: compare whether early updates correlate with longer survival.

### 7. updates_count

Automatic factor. Count of observed metadata/version updates during the app lifetime.

Allowed value:

- integer `0` or greater

Decision use: compare whether active maintenance correlates with longer survival.

### 8. survival_bucket

Automatic factor based on app lifetime.

Allowed values:

- `0-7`
- `8-14`
- `15-30`
- `31-60`
- `60+`

Decision use: group apps into survival cohorts for simple analysis.

## Do not collect in v1

Do not add these factors yet:

- icon color
- description length
- app size
- title character count
- title word count
- keyword density
- exact screenshot color palette

These can be collected later only if there is a concrete decision hypothesis.

## Minimal workflow

1. Store app facts in `apps`, `app_snapshots`, `app_availability_checks`, `app_rankings`, and `app_events`.
2. Add manual labels for the first five factors in `app_annotations`.
3. Generate the last three factors from existing lifecycle and snapshot data.
4. Run analysis against `app_lifecycle_summary` joined to `app_annotations`.
5. Review which factors produce useful separation between short-lived and long-lived apps.

## Example SQL

Read factor values for analysis:

```sql
SELECT
  app_id,
  annotation_type,
  value->>'value' AS factor_value,
  confidence,
  created_by,
  created_at
FROM app_annotations
WHERE annotation_type IN (
  'mask_type',
  'title_type',
  'icon_style',
  'screenshots_style',
  'gambling_visibility',
  'first_update',
  'updates_count',
  'survival_bucket'
);
```

Compare survival by one factor:

```sql
SELECT
  an.value->>'value' AS mask_type,
  COUNT(*) AS apps_count,
  ROUND(AVG(ls.lifetime_days), 2) AS avg_lifetime_days
FROM app_annotations an
JOIN app_lifecycle_summary ls ON ls.app_id = an.app_id
WHERE an.annotation_type = 'mask_type'
GROUP BY an.value->>'value'
ORDER BY avg_lifetime_days DESC NULLS LAST;
```
