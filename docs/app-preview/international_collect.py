#!/usr/bin/env python3
"""Read existing VoiceMemo ASC reports; never create requests or alter listings."""
import concurrent.futures,collections,csv,gzip,hashlib,io,json,pathlib,sys,datetime
import requests
sys.path.insert(0,'/Users/entaku/repository/memo/scripts')
import get_appstore_analytics as auth
OUT=pathlib.Path(__file__).resolve().parent/'international-evidence'
HEAD=auth.get_headers(); BASE=auth.BASE_URL

def get(url):
 r=requests.get(url if url.startswith('https://') else BASE+url,headers=HEAD,timeout=60);r.raise_for_status();return r.json()
def pages(url):
 a=[]
 while url:
  j=get(url);a+=j['data'];url=j.get('links',{}).get('next')
 return a

def instance(item):
 segs=pages('/analyticsReportInstances/'+item['id']+'/segments?limit=200')
 rows=[];hashes=[]
 for seg in segs:
  r=requests.get(seg['attributes']['url'],timeout=60);r.raise_for_status();b=r.content
  hashes.append({'id':seg['id'],'sha256':hashlib.sha256(b).hexdigest()})
  try:t=gzip.decompress(b).decode('utf-8-sig')
  except gzip.BadGzipFile:t=b.decode('utf-8-sig')
  rows+=list(csv.DictReader(io.StringIO(t),delimiter='\t'))
 return {'id':item['id'],'attributes':item['attributes'],'segments':hashes,'rows':rows}

def main():
 reports=json.loads((OUT/'reports.json').read_text());result={}
 for report in reports:
  inst=[x for x in pages('/analyticsReports/'+report['id']+'/instances?limit=200') if x['attributes']['granularity']=='DAILY']
  with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:data=list(pool.map(instance,inst))
  # Retain the latest complete instance slice for each event Date, not processing month.
  chosen={};manifest=[]
  for d in sorted(data,key=lambda d:(d['attributes']['processingDate'],d['id'])):
   bydate=collections.defaultdict(list)
   for row in d['rows']:bydate[row.get('Date','')].append(row)
   for day,rows in bydate.items():
    if '2026-11-01'<=day<='2026-11-30':chosen[day]={'instance':d['id'],'processingDate':d['attributes']['processingDate'],'rows':rows}
   manifest.append({k:v for k,v in d.items() if k!='rows'}|{'row_count':len(d['rows']),'event_dates':sorted(bydate)})
  schema=sorted({k for d in data for row in d['rows'] for k in row})
  values={k:sorted({r.get(k,'') for d in data for r in d['rows']})[:35] for k in ['Territory','Country','Download Type','Event','Source Type'] if k in schema}
  agg=collections.Counter();daily=collections.Counter()
  for day,entry in chosen.items():
   for r in entry['rows']:
    n=int(r.get('Counts',r.get('Sessions','0')) or 0)
    key=(r.get('Territory',r.get('Country','UNKNOWN')),r.get('Download Type',r.get('Event','Sessions')),r.get('Source Type',''))
    agg[key]+=n;daily[(day,key[1])]+=n
  result[report['name']]={'schema':schema,'dimension_values':values,'days':sorted(chosen),'chosen_instances':{d:{k:v for k,v in x.items() if k!='rows'} for d,x in chosen.items()},'aggregates':[dict(territory=k[0],event=k[1],source=k[2],count=v) for k,v in sorted(agg.items())],'daily':[dict(date=k[0],event=k[1],count=v) for k,v in sorted(daily.items())],'manifest':manifest}
  print(report['name'],'days',len(chosen),'schema',schema,'values',values,flush=True)
  (OUT/'analytics.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
 if len(result)!=3:raise RuntimeError('Missing report')
 print('Done')
if __name__=='__main__':main()
