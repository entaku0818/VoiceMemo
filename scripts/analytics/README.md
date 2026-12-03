# VoiceMemo production analytics

`first_recording.sql` is the maintained production-only replacement for memo's
`orchestration/results/2026-11-25-voicememo-first-recording.sql` (the same repair
was applied there on 2026-12-03). It retains release-version/time and maturity
parameters, excludes the development bundle and debug events, and uses a
half-open 24-hour save window. Saves after upgrading count for the same instance.

`country_cohorts.sql` adds first-open-country cohorts, calendar D1/D7 and a
parameterized list of instrumented releases. Missing daily exports invalidate
rates. Uninstrumented history and zero eligible denominators return NULL.
Countries use GA4 geo.country, not ASC storefront. No IDs leave either query.

The caller must set export_through_date to the last daily date whose D+3
late-arrival period has completed, verify the property timezone, and supply
actual public release times. No tables/views/schedules are installed.

Run the actual SQL against synthetic BigQuery temporary tables:

    python3 scripts/analytics/test_sql.py

This runs 10 assertions, including development/debug exclusion, deduplication,
release/version scope, updated-version saves, midnight/calendar D1, the exact
24-hour boundary, immature D7, uninstrumented history, and missing daily tables.
It requires existing BigQuery credentials; no login or permanent dataset changes.
Use --emit-only to inspect the entire test script before execution.
