#!/usr/bin/env python3
"""Execute relevant SQL against a real Schema 5 DB; models migration logic, not Dart."""
from verify_schema import connection,migrate,ROOT
from datetime import datetime
from zoneinfo import ZoneInfo
import re,json
c=connection();migrate(c,0,5)
zone=ZoneInfo('Asia/Taipei')
start=datetime(2026,12,10,23,43,tzinfo=zone);end=datetime(2026,12,11,7,57,tzinfo=zone)
hours=(end-start).total_seconds()/3600
c.execute('INSERT INTO daily_metrics(day,sleep,energy) VALUES(?,?,?)',('2026-12-11',hours,4))
key='sleep_log_v1';pref='INSERT INTO preferences(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value'
old={'active':None,'sessions':[{'start':start.isoformat(),'end':end.isoformat(),'day':'2026-12-11'}]}
c.execute(pref,(key,json.dumps(old)))
# Model guarded move of equal tracked value; do not delete the row or other fields.
c.execute('BEGIN IMMEDIATE')
c.execute('UPDATE daily_metrics SET sleep=NULL WHERE day=? AND abs(sleep-?)<0.000001',('2026-12-11',hours))
c.execute('INSERT INTO daily_metrics(day,sleep) VALUES(?,?) ON CONFLICT(day) DO UPDATE SET sleep=excluded.sleep WHERE daily_metrics.sleep IS NULL',('2026-12-10',hours))
new={'date_policy':'bedtime_v2','active':None,'active_day':None,'sessions':[dict(old['sessions'][0],day='2026-12-10')]};c.execute(pref,(key,json.dumps(new)));c.execute('COMMIT')
assert c.execute('SELECT sleep,energy FROM daily_metrics WHERE day=?',('2026-12-11',)).fetchone()==(None,4)
assert c.execute('SELECT sleep FROM daily_metrics WHERE day=?',('2026-12-10',)).fetchone()==(hours,)
assert json.loads(c.execute('SELECT value FROM preferences WHERE key=?',(key,)).fetchone()[0])==new
print('PASS sleep bedtime-date migration SQLite simulation: duration and energy preserved')
# Exercise/program imports: execute literal insert statements copied from Dart source.
s=(ROOT/'lib/features/connect/data/connect_repository.dart').read_text()
c.execute("INSERT INTO exercises(id,name,measurement) VALUES('e','Row','loadReps')")
c.execute("INSERT INTO programs(id,name,schedule_kind) VALUES('old','Old','flexible')")
def query(fragment):
    m=re.search(r'''(?:"|')((?:INSERT INTO )[^"\n]*?'''+re.escape(fragment)+r'''[^"\n]*?)(?:"|')''',s)
    if m:return m.group(1)
    raise AssertionError(fragment)
# New weekly program SQL fixture, then a failed transaction leaves data intact.
c.execute('BEGIN IMMEDIATE');c.execute("INSERT INTO programs(id,name,schedule_kind) VALUES(?,?,'weekly')",('new','New'))
for frag,args in [('workout_templates(id,program_id,name,position)',('t','new','A',0)),('schedule_slots(id,program_id,position,weekday,template_id)',('slot','new',0,1,'t')),('template_exercises(id,template_id,exercise_id,position,target_sets,target_reps_min,target_reps_max)',('te','t','e',0,2,6,8))]:c.execute(query(frag),args)
c.execute('COMMIT')
assert c.execute('SELECT name FROM programs ORDER BY id').fetchall()==[('New',),('Old',)]
assert c.execute('SELECT target_sets,target_reps_min,target_reps_max FROM template_exercises').fetchone()==(2,6,8)
c.execute('BEGIN IMMEDIATE')
try:
    c.execute("INSERT INTO programs(id,name,schedule_kind) VALUES('bad','Bad','weekly')")
    c.execute(query('workout_templates(id,program_id,name,position)'),('bad-t','bad','A',0))
    c.execute(query('template_exercises(id,template_id,exercise_id,position,target_sets,target_reps_min,target_reps_max)'),('bad-e','bad-t','missing',0,2,6,8))
    raise AssertionError('Foreign key should fail')
except Exception as e:
    import sqlite3
    assert isinstance(e,sqlite3.IntegrityError),e
    c.execute('ROLLBACK')
assert c.execute("SELECT count(*) FROM programs WHERE id='bad'").fetchone()==(0,)
assert not c.execute('PRAGMA foreign_key_check').fetchall()
print('PASS Connect new program and rollback SQL simulation')
# Snapshot queries syntax and output structure (use the actual source SQL).
for stmt in re.findall(r"(?:\"|')(SELECT [^\n]*?)(?:\"|')\s*,\s*\[",s):
    if 'WHERE status=' in stmt:continue
    # embedded quote conditions are tested independently below.
    n=stmt.count('?');c.execute(stmt,['2026-12-10','2026-12-11'][:n] if n<=2 else [None]*n).fetchall()
workouts=re.search(r'"(SELECT id,started_at_utc,finished_at_utc,template_name_snapshot,program_name_snapshot FROM workout_sessions.*?)"',s).group(1)
assert c.execute(workouts,['2026-12-09T16:00:00Z','2026-12-11T16:00:00Z']).fetchall()==[]
print('PASS Connect snapshot query syntax on Schema 5')
