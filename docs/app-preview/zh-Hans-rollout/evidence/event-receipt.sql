-- Read only. Production iOS stream, no content or instance IDs returned.
SELECT geo.country AS country, app_info.id AS bundle_id, app_info.version AS version,
 event_name, COUNT(*) AS event_count, COUNT(DISTINCT NULLIF(user_pseudo_id,'')) AS instances,
 COUNTIF(NULLIF(user_pseudo_id,'') IS NULL) AS missing_instance_id,
 MIN(event_date) AS first_event_date, MAX(event_date) AS last_event_date
FROM `voilog.analytics_336479548.events_*`
WHERE _TABLE_SUFFIX BETWEEN '20261101' AND '20261202'
 AND platform='IOS' AND stream_id='4133035803'
 AND event_name IN ('first_open','recording_saved','recording_started','recording_completed','session_start','user_engagement')
GROUP BY 1,2,3,4
ORDER BY country,version,event_name
