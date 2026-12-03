-- Read only. Country = geo.country at first_open, not App Store Territory.
-- GA4 property timezone Etc/GMT-9 (UTC+9); finalized daily exports through Nov29.
-- All return events may be on a newer app version; production bundle/stream only.
DECLARE stable_through DATE DEFAULT DATE '2026-11-29';
WITH base AS (
 SELECT PARSE_DATE('%Y%m%d',event_date) AS event_day,
  TIMESTAMP_MICROS(event_timestamp) AS event_at,event_name,
  NULLIF(user_pseudo_id,'') AS instance_id,
  COALESCE(NULLIF(geo.country,''),'(unknown)') AS country,app_info.version AS version
 FROM `voilog.analytics_336479548.events_*`
 WHERE _TABLE_SUFFIX BETWEEN '20261101' AND '20261202'
  AND platform='IOS' AND stream_id='4133035803' AND app_info.id='com.entaku.VoiLog'
  AND event_name IN ('first_open','recording_saved','session_start','user_engagement')
  AND NOT EXISTS(SELECT 1 FROM UNNEST(event_params) p WHERE p.key IN ('debug_mode','firebase_debug') AND p.value.int_value=1)
), firsts AS (
 SELECT instance_id, event_at AS opened_at,event_day AS opened_day,country,version
 FROM base WHERE event_name='first_open' AND instance_id IS NOT NULL
  AND event_day BETWEEN DATE '2026-11-01' AND DATE '2026-11-30'
 QUALIFY ROW_NUMBER() OVER(PARTITION BY instance_id ORDER BY event_at)=1
), outcomes AS (
 SELECT f.*,
  TIMESTAMP_ADD(opened_at,INTERVAL 24 HOUR)<TIMESTAMP(DATE_ADD(stable_through,INTERVAL 1 DAY),'Asia/Tokyo') AS matured_24h,
  DATE_ADD(opened_day,INTERVAL 1 DAY)<=stable_through AS matured_d1,
  DATE_ADD(opened_day,INTERVAL 7 DAY)<=stable_through AS matured_d7,
  EXISTS(SELECT 1 FROM base e WHERE e.instance_id=f.instance_id AND e.event_name='recording_saved'
   AND e.event_day<=stable_through AND e.event_at>=f.opened_at AND e.event_at<TIMESTAMP_ADD(f.opened_at,INTERVAL 24 HOUR)) AS saved24,
  EXISTS(SELECT 1 FROM base e WHERE e.instance_id=f.instance_id AND e.event_name IN ('session_start','user_engagement')
   AND e.event_day=DATE_ADD(f.opened_day,INTERVAL 1 DAY) AND e.event_at>f.opened_at) AS returned_d1,
  EXISTS(SELECT 1 FROM base e WHERE e.instance_id=f.instance_id AND e.event_name IN ('session_start','user_engagement')
   AND e.event_day=DATE_ADD(f.opened_day,INTERVAL 7 DAY) AND e.event_at>f.opened_at) AS returned_d7
 FROM firsts f
), summaries AS (
 SELECT 'november_all_versions' AS cohort_scope,country,
  COUNT(*) AS first_open_instances,
  COUNTIF(matured_d1) AS d1_denominator, COUNTIF(matured_d1 AND returned_d1) AS d1_numerator,
  COUNTIF(matured_d7) AS d7_denominator, COUNTIF(matured_d7 AND returned_d7) AS d7_numerator,
  CAST(NULL AS INT64) AS saved24_denominator,CAST(NULL AS INT64) AS saved24_numerator
 FROM outcomes GROUP BY ROLLUP(country)
 UNION ALL
 SELECT 'instrumented_1.17.5_1.17.6_after_release',country,
  COUNT(*),COUNTIF(matured_d1),COUNTIF(matured_d1 AND returned_d1),
  COUNTIF(matured_d7),COUNTIF(matured_d7 AND returned_d7),
  COUNTIF(matured_24h),COUNTIF(matured_24h AND saved24)
 FROM outcomes WHERE (version='1.17.5' AND opened_at>=TIMESTAMP '2026-11-25 18:05:44+00')
  OR (version='1.17.6' AND opened_at>=TIMESTAMP '2026-11-30 09:41:57+00')
 GROUP BY ROLLUP(country)
)
SELECT COALESCE(country,'ALL') AS first_open_country,cohort_scope,first_open_instances,
 saved24_denominator,saved24_numerator,SAFE_DIVIDE(saved24_numerator,saved24_denominator) AS saved24_rate,
 d1_denominator,d1_numerator,SAFE_DIVIDE(d1_numerator,d1_denominator) AS d1_rate,
 d7_denominator,d7_numerator,SAFE_DIVIDE(d7_numerator,d7_denominator) AS d7_rate,
 CAST(stable_through AS STRING) AS stable_through,
 CAST(CURRENT_TIMESTAMP() AS STRING) AS queried_at
FROM summaries ORDER BY cohort_scope,first_open_instances DESC
