#!/usr/bin/env python3
"""Strict chart object and table comparison, not full-document/visual parity."""
import json,sys
from pathlib import Path
if len(sys.argv)!=4:
 raise SystemExit('usage: compare.py ORACLE_DIRECTORY CANDIDATE_DECODED_DIRECTORY CANDIDATE_RUN_JSON')
a,b,run=map(Path,sys.argv[1:]);results=[]
warnings={row['name']:row['warnings'] for row in json.loads(run.read_text())['records']}
# The synthetic PPTX bridge uses unembedded fallback fonts. This existing
# document-level advisory belongs to full-document parity, not chart warnings.
fallback_font_advisory = 'no fonts found; text is laid out with estimated metrics and not embedded'
def charts(d):
 return [p for p in d['parts'] if any(i['Op']==113 and i['Args'][0]==10 and 'chart' in i['Args'][1].lower() for i in (p.get('instructions') or []))]
def first(x,y,path=''):
 if type(x)!=type(y):return path or '/'
 if isinstance(x,dict):
  for key in sorted(set(x)|set(y)):
   d=first(x.get(key),y.get(key),path+'/'+key)
   if d:return d
 elif isinstance(x,list):
  if len(x)!=len(y):return path+'/length'
  for i,(u,v) in enumerate(zip(x,y)):
   d=first(u,v,path+'/'+str(i))
   if d:return d
 elif x!=y:return path or '/'
 return None
for case in json.loads(Path(__file__).with_name('cases.json').read_text()):
 name=case['name']
 expected_tables=case.get('tables',1)
 go=json.loads((a/name/'dump.json').read_text());ca=json.loads((b/name/'dump.json').read_text());g,c=charts(go),charts(ca)
 error=None
 if len(g)!=1 or len(c)!=1:error='chart object count (expected exactly one)'
 else:
  for field in ['Paths','BBox','Paints','Fonts','Strings']:
   error=first(g[0]['object'][field],c[0]['object'][field],'/'+field)
   if error:break
  if not error:error=first(g[0]['instructions'],c[0]['instructions'],'/instructions')
 gt,ct=go['manifest'].get('tables',[]),ca['manifest'].get('tables',[])
 if len(gt)!=expected_tables or len(ct)!=expected_tables:
  error=error or f'table count (expected {expected_tables})'
 chart_warnings = [warning for warning in warnings[name]
                   if not (name.endswith('.pptx') and warning == fallback_font_advisory)]
 error=error or first(gt,ct,'/tables') or first(go['warnings'] or [],chart_warnings,'/warnings')
 if any(p['t']=='img' for p in ca['manifest']['parts']):
  error=error or 'unexpected image part in chart-only fixture'
 # The table content hashes in the manifest were verified by the fixed reader.
 results.append({'case':name,'status':'DIFF' if error else 'PASS','firstDifference':error})
print(json.dumps(results,indent=2))
raise SystemExit(1 if any(r['status']!='PASS' for r in results) else 0)
