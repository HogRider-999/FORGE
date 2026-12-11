#!/usr/bin/env python3
"""End-to-end MCP stdio smoke tests; no ChatGPT host or real private data."""
from pathlib import Path
import subprocess,tempfile,os,json
root=Path(__file__).resolve().parents[1]
server=root/'plugins/forge-connect/server/index.mjs'
with tempfile.TemporaryDirectory() as d:
    home=Path(d); folder=home/'ForgeConnect';folder.mkdir()
    snapshot={'schema':'forge.snapshot.v1','exported_at_utc':'2026-12-11T03:00:00Z','from_day':'2026-12-10','through_day':'2026-12-11','exercise_catalog':[{'id':'e','name':'划船','aliases':['Cable row','划船'],'muscle':'Back','equipment':'Cable','measurement':'loadReps'}],'workouts':[{'exercises':[]}],'nutrition_targets':None}
    env={**os.environ,'HOME':d,'USERPROFILE':d}
    p=subprocess.Popen(['node',str(server)],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,env=env)
    i=0
    def rpc(method,params=None):
        global i
        i+=1
        p.stdin.write(json.dumps({'jsonrpc':'2.0','id':i,'method':method,'params':params or {}})+'\n');p.stdin.flush()
        row=json.loads(p.stdout.readline());assert row['id']==i,row;return row['result']
    def call(name,args={}):return rpc('tools/call',{'name':name,'arguments':args})
    def value(r):assert not r.get('isError'),r;return json.loads(r['content'][0]['text'])
    try:
        assert rpc('initialize',{'protocolVersion':'2025-06-18'})['protocolVersion']=='2025-06-18'
        assert len(rpc('tools/list')['tools'])==4
        assert call('get_snapshot_info').get('isError') is True
        (folder/'snapshot.json').write_text(json.dumps(snapshot),encoding='utf8')
        assert value(call('get_snapshot_info'))['exercise_count']==1
        assert value(call('search_exercises',{'query':'cable row'}))['records'][0]['id']=='e'
        assert value(call('get_records',{'section':'recovery_days'}))['available'] is False
        assert value(call('get_records',{'section':'workouts'}))['total']==1
        args={'program':{'name':'Upper','days':[{'weekday':1,'name':'A','exercises':[{'exercise_id':'e','sets':2,'reps_min':6,'reps_max':8}]}]},'nutrition_targets':{'kcal':2400,'protein':150,'carbs':270,'fat':80}}
        r=value(call('create_plan_draft',args));path=Path(r['saved_as']);assert path.parent==folder/'drafts';assert r['applied'] is False;assert json.loads(path.read_text())==r['plan']
        bad=json.loads(json.dumps(args));bad['program']['days'][0]['exercises'][0]['exercise_id']='unknown';assert call('create_plan_draft',bad).get('isError') is True
        bad=json.loads(json.dumps(args));bad['nutrition_targets']['kcal']=9000;assert call('create_plan_draft',bad).get('isError') is True
        assert len(list((folder/'drafts').glob('*.json')))==1
        assert json.loads((folder/'snapshot.json').read_text())==snapshot
        print('PASS MCP stdio initialize, tool list, missing snapshot, catalog aliases, section gating, pagination, validated draft, invalid IDs/macros and no snapshot mutation')
    finally:
        p.stdin.close();p.wait(timeout=5)
        assert p.returncode==0,p.stderr.read()
