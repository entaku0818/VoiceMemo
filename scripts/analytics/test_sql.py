#!/usr/bin/env python3
"""Run the actual analytics SQL against anonymous synthetic BigQuery TEMP tables.
No production events are read and no permanent objects are created.
"""
from pathlib import Path
import subprocess
ROOT = Path(__file__).resolve().parent
PARAMS = {
 'cohort_start_date': "DATE '2026-11-26'",
 'cohort_end_date': "DATE '2026-11-29'",
 'export_through_date': "DATE '2026-11-29'",
 'analytics_time_zone': "'Asia/Tokyo'",
 'public_app_version': "'1.17.5'",
 'public_release_at': "TIMESTAMP '2026-11-25 18:05:44+00'",
 'releases': "[STRUCT('1.17.5' AS version,TIMESTAMP '2026-11-25 18:05:44+00' AS released_at)]",
}
def query(name):
 s=(ROOT/name).read_text()
 # Country query's declaration belongs at the top of the test script, not inside a table expression.
 s='\n'.join(l for l in s.splitlines() if not l.startswith('DECLARE '))
 s=s.replace('`voilog.analytics_336479548.events_*`','fixture_events').replace('_TABLE_SUFFIX','fixture_suffix')
 s=s.replace('`voilog.analytics_336479548.INFORMATION_SCHEMA.TABLES`','fixture_tables')
 for k,v in PARAMS.items(): s=s.replace('@'+k,v)
 return s.strip().removesuffix(';')
PRELUDE="""
DECLARE stable_through DATE DEFAULT DATE '2026-11-29';
CREATE TEMP TABLE fixture_events (
 fixture_suffix STRING,event_date STRING,event_name STRING,user_pseudo_id STRING,event_timestamp INT64,
 platform STRING,stream_id STRING,app_info STRUCT<id STRING,version STRING>,
 geo STRUCT<country STRING>,event_params ARRAY<STRUCT<key STRING,value STRUCT<int_value INT64>>>
);
CREATE TEMP TABLE fixture_tables AS SELECT FORMAT_DATE('events_%Y%m%d',d) table_name,'BASE TABLE' table_type
 FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2026-11-26',DATE '2026-11-29')) d;
"""
rows=[]
def event(uid,name,at,bundle='com.entaku.VoiLog',version='1.17.5',debug=None,country='China'):
 # Synthetic instance labels only. Date suffix is property day in UTC+9.
 params='[]' if debug is None else f"[STRUCT('{debug}' AS key,STRUCT(1 AS int_value) AS value)]"
 rows.append(f"(FORMAT_TIMESTAMP('%Y%m%d',TIMESTAMP '{at}','Asia/Tokyo'),FORMAT_TIMESTAMP('%Y%m%d',TIMESTAMP '{at}','Asia/Tokyo'),'{name}',{('NULL' if uid is None else repr(uid))},UNIX_MICROS(TIMESTAMP '{at}'),'IOS','4133035803',STRUCT('{bundle}','{version}'),STRUCT('{country}'),{params})")
# Valid saved cohort, duplicate first_open/save, save after updating version, D1 return, country changes.
event('saved','first_open','2026-11-26 01:00:00+00');event('saved','first_open','2026-11-26 01:01:00+00')
event('saved','recording_saved','2026-11-26 02:00:00+00',version='1.17.6')
event('saved','recording_saved','2026-11-26 02:01:00+00')
event('saved','session_start','2026-11-27 01:00:00+00',country='Japan')
# Exactly 24h must be excluded. Missing save is a legitimate zero once instrumented.
event('boundary','first_open','2026-11-26 03:00:00+00');event('boundary','recording_saved','2026-11-27 03:00:00+00')
event('no-save','first_open','2026-11-26 04:00:00+00')
# Before release, uninstrumented old version, development and both debug markers excluded.
event('pre-release','first_open','2026-11-25 16:00:00+00')
event('old','first_open','2026-11-26 01:00:00+00',version='1.17.4')
for uid,bundle,debug in [('dev','com.entaku.VoiLogDevelop',None),('debug','com.entaku.VoiLog','debug_mode'),('firebase','com.entaku.VoiLog','firebase_debug')]:
 event(uid,'first_open','2026-11-26 01:00:00+00',bundle=bundle,debug=debug)
 event(uid,'recording_saved','2026-11-26 02:00:00+00',bundle=bundle,debug=debug)
# End-of-day launch and calendar D1, no 24h window maturity at stable boundary.
event('late','first_open','2026-11-28 14:59:00+00');event('late','recording_saved','2026-11-28 15:01:00+00')
event('late','user_engagement','2026-11-28 15:01:00+00')
event('immature','first_open','2026-11-29 01:00:00+00')
# Null IDs do not become a cohort.
event(None,'first_open','2026-11-26 01:00:00+00')
sql=PRELUDE+'\nINSERT fixture_events VALUES\n'+',\n'.join(rows)+';\n'
sql+='CREATE TEMP TABLE recording_result AS '+query('first_recording.sql')+';\n'
sql+="""
ASSERT (SELECT first_open_instances=5 FROM recording_result) AS 'production/debug/release/version scope and dedup';
ASSERT (SELECT recording_saved_24h_instances=2 AND observed_24h_instances=4 FROM recording_result) AS 'half-open 24h, newer save, midnight';
ASSERT (SELECT immature_first_open_instances=1 FROM recording_result) AS 'immature 24h excluded';
ASSERT (SELECT first_open_events_missing_instance_id=1 FROM recording_result) AS 'missing ID audit';
"""
sql+='CREATE TEMP TABLE country_result AS '+query('country_cohorts.sql')+';\n'
sql+="""
ASSERT (SELECT first_open_instances=5 AND saved24_numerator=2 AND saved24_denominator=4 FROM country_result WHERE first_open_country='China' AND cohort_scope='instrumented_after_release') AS 'instrumented country cohort';
ASSERT (SELECT d1_numerator=2 AND d1_denominator=4 FROM country_result WHERE first_open_country='China' AND cohort_scope='instrumented_after_release') AS 'country fixed at first_open, calendar D1';
ASSERT (SELECT d7_denominator=0 AND d7_rate IS NULL FROM country_result WHERE first_open_country='China' AND cohort_scope='instrumented_after_release') AS 'immature D7 NULL';
ASSERT (SELECT saved24_rate IS NULL FROM country_result WHERE first_open_country='China' AND cohort_scope='all_versions') AS 'uninstrumented history NULL';
DELETE fixture_tables WHERE table_name='events_20261127';
"""
sql+='CREATE TEMP TABLE missing_result AS '+query('first_recording.sql')+';\n'
sql+="ASSERT (SELECT missing_daily_table_count=1 AND recording_saved_24h_rate IS NULL FROM missing_result) AS 'missing daily invalidates rate';\n"
sql+='CREATE TEMP TABLE missing_country AS '+query('country_cohorts.sql')+';\n'
sql+="ASSERT (SELECT COUNTIF(saved24_rate IS NOT NULL OR d1_rate IS NOT NULL OR d7_rate IS NOT NULL)=0 FROM missing_country) AS 'missing daily invalidates every country rate';\n"
sql+="SELECT 'PASS' result,10 assertions;\n"
if __name__=='__main__':
 import argparse
 parser=argparse.ArgumentParser();parser.add_argument('--emit-only',action='store_true');args=parser.parse_args()
 if args.emit_only: print(sql)
 else:
  result=subprocess.run(['bq','--project_id=voilog','query','--use_legacy_sql=false','--maximum_bytes_billed=1000000000','--format=json'],input=sql,text=True,capture_output=True)
  print(result.stdout);print(result.stderr)
  raise SystemExit(result.returncode)
