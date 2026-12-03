-- シンプル録音 iOS、全地域・全流入の初回起動から24時間以内の録音保存率。
-- public_app_version (STRING): 計測を含む公開版の app_info.version。
-- public_release_at (TIMESTAMP): App Store で公開を確認した時刻。
-- cohort_start_date / cohort_end_date (DATE): 初回起動を集計する GA4 プロパティ日付の両端。
-- export_through_date (DATE): GA4 の遅延反映期間を過ぎた日次エクスポートの最終日。
-- analytics_time_zone (STRING): GA4 プロパティのタイムゾーン。2026-11-25確認時は Etc/GMT-9（UTC+9）。
-- 日次テーブルの遅延反映期間の確認先 https://support.google.com/analytics/answer/7029846
-- 公開時刻とバージョンで絞るため、公開後に同じバージョンを使うテスト配信は区別できない。
-- 夏時間の開始をまたぐ場合も24時間後を含められるよう、最終日の2日後まで走査する。
-- 対象版の録音保存イベントが未着、日次テーブルに欠落、または分母ゼロの場合は率を NULL にする。

WITH scanned_events AS (
  SELECT
    PARSE_DATE('%Y%m%d', _TABLE_SUFFIX) AS export_date,
    event_name,
    NULLIF(user_pseudo_id, '') AS instance_id,
    TIMESTAMP_MICROS(event_timestamp) AS event_at,
    app_info.version AS app_version
  FROM `voilog.analytics_336479548.events_*`
  WHERE _TABLE_SUFFIX BETWEEN FORMAT_DATE('%Y%m%d', @cohort_start_date)
    AND FORMAT_DATE('%Y%m%d', LEAST(@export_through_date, DATE_ADD(@cohort_end_date, INTERVAL 2 DAY)))
    AND REGEXP_CONTAINS(_TABLE_SUFFIX, r'^[0-9]{8}$')
    AND platform = 'IOS'
    AND stream_id = '4133035803'
    AND app_info.id = 'com.entaku.VoiLog'
    AND NOT EXISTS (
      SELECT 1 FROM UNNEST(event_params) AS p
      WHERE p.key IN ('debug_mode', 'firebase_debug') AND p.value.int_value = 1
    )
    AND event_name IN ('first_open', 'recording_saved')
),
release_first_opens AS (
  SELECT instance_id, event_at
  FROM scanned_events
  WHERE event_name = 'first_open'
    AND app_version = @public_app_version
    AND export_date <= @cohort_end_date
    AND event_at >= @public_release_at
),
instance_first_opens AS (
  SELECT instance_id, MIN(event_at) AS first_open_at
  FROM release_first_opens
  WHERE instance_id IS NOT NULL
  GROUP BY instance_id
),
mature_cohort AS (
  SELECT instance_id, first_open_at
  FROM instance_first_opens
  WHERE TIMESTAMP_ADD(first_open_at, INTERVAL 24 HOUR)
    < TIMESTAMP(DATE_ADD(@export_through_date, INTERVAL 1 DAY), @analytics_time_zone)
),
cohort_outcomes AS (
  SELECT cohort.instance_id, COUNT(saves.event_at) > 0 AS saved_within_24h
  FROM mature_cohort AS cohort
  LEFT JOIN scanned_events AS saves
    ON saves.instance_id = cohort.instance_id
    AND saves.event_name = 'recording_saved'
    AND saves.event_at >= cohort.first_open_at
    AND saves.event_at < TIMESTAMP_ADD(cohort.first_open_at, INTERVAL 24 HOUR)
  GROUP BY cohort.instance_id
),
missing_daily_exports AS (
  SELECT COUNTIF(tables.table_name IS NULL) AS missing_daily_table_count
  FROM UNNEST(GENERATE_DATE_ARRAY(
    @cohort_start_date,
    LEAST(@export_through_date, DATE_ADD(@cohort_end_date, INTERVAL 2 DAY))
  )) AS export_date
  LEFT JOIN `voilog.analytics_336479548.INFORMATION_SCHEMA.TABLES` AS tables
    ON tables.table_name = FORMAT_DATE('events_%Y%m%d', export_date)
    AND tables.table_type = 'BASE TABLE'
),
totals AS (
  SELECT
    (SELECT COUNT(*) FROM release_first_opens) AS first_open_events,
    (SELECT COUNTIF(instance_id IS NULL) FROM release_first_opens) AS first_open_events_missing_instance_id,
    (SELECT COUNT(*) FROM instance_first_opens) AS first_open_instances,
    (SELECT COUNT(*) FROM cohort_outcomes) AS observed_24h_instances,
    (SELECT COUNTIF(saved_within_24h) FROM cohort_outcomes) AS recording_saved_24h_instances,
    (SELECT COUNT(*) FROM scanned_events
      WHERE event_name = 'recording_saved'
        AND app_version = @public_app_version
        AND event_at >= @public_release_at) AS release_recording_saved_events,
    missing_daily_table_count
  FROM missing_daily_exports
)
SELECT
  @public_app_version AS first_open_app_version,
  @cohort_start_date AS cohort_start_date,
  @cohort_end_date AS cohort_end_date,
  @export_through_date AS export_through_date,
  @analytics_time_zone AS analytics_time_zone,
  totals.*,
  first_open_instances - observed_24h_instances AS immature_first_open_instances,
  CASE WHEN missing_daily_table_count = 0 AND release_recording_saved_events > 0
    THEN SAFE_DIVIDE(recording_saved_24h_instances, observed_24h_instances)
  END AS recording_saved_24h_rate
FROM totals;
