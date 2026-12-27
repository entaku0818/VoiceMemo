-- GA4 daily export. Set an observation window that includes trial starts and renewals.
-- Only aggregate results leave BigQuery. No conversion observed does not imply expiry.
DECLARE first_day STRING DEFAULT '20261128';
DECLARE last_day STRING DEFAULT '20261226';

WITH events AS (
  SELECT user_pseudo_id AS device, event_timestamp AS ts, event_name AS action,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key='trial_start_day') AS trial_day,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key='subscription_state') AS tier
  FROM `voilog.analytics_336479548.events_*`
  WHERE _TABLE_SUFFIX BETWEEN first_day AND last_day AND platform='IOS'
    AND user_pseudo_id IS NOT NULL AND event_name IN (
      'paywall_trial_started','paywall_trial_converted',
      'ai_transcription_started','ai_transcription_completed','ai_minutes_started','ai_minutes_completed')
), starts AS (
  SELECT device, trial_day, MIN(ts) AS began,
    LEAD(MIN(ts)) OVER (PARTITION BY device ORDER BY MIN(ts)) AS next_start
  FROM events WHERE action='paywall_trial_started' AND trial_day IS NOT NULL
  GROUP BY device, trial_day HAVING COUNT(*)=1
), windows AS (
  SELECT s.*, MIN(e.ts) AS converted
  FROM starts s LEFT JOIN events e ON e.device=s.device AND e.trial_day=s.trial_day
    AND e.action='paywall_trial_converted' AND e.ts>s.began
    AND (s.next_start IS NULL OR e.ts<s.next_start)
  GROUP BY s.device,s.trial_day,s.began,s.next_start
), behavior AS (
  SELECT w.device,w.trial_day,w.converted IS NOT NULL AS paid,
    COUNTIF(e.action='ai_transcription_completed')>0 AS transcribed,
    COUNTIF(e.action='ai_minutes_completed')>0 AS minutes_generated,
    COUNTIF(ENDS_WITH(e.action,'_started')) AS attempts
  FROM windows w LEFT JOIN events e ON e.device=w.device AND e.tier='trial'
    AND STARTS_WITH(e.action,'ai_') AND e.ts>w.began
    AND (w.next_start IS NULL OR e.ts<w.next_start)
    AND (w.converted IS NULL OR e.ts<w.converted)
  GROUP BY w.device,w.trial_day,w.converted
)
SELECT transcribed,minutes_generated,attempts>0 AS attempted,COUNT(*) AS observed_trials,
  COUNTIF(paid) AS observed_conversions
FROM behavior GROUP BY 1,2,3;
