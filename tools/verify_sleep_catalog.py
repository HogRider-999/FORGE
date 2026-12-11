#!/usr/bin/env python3
"""Validate seed rows using real SQLite; sleep persistence is a SQL-level simulation."""
from verify_schema import connection, migrate
from pathlib import Path
import re, json
root=Path(__file__).resolve().parents[1]
text=(root/'lib/features/training/data/exercise_repository.dart').read_text()
rows=re.findall(r"\('([a-f0-9-]+)', '((?:\\'|[^'])*)', '([^']*)', ExerciseMeasurement\.(\w+), '([^']+)', '([^']+)'\)",text)
assert len(rows)==583
for idx in (0,1,2): assert len({r[idx].strip().casefold() for r in rows})==583
print('PASS 583 unique catalog IDs and bilingual names')
db=connection();migrate(db,0,5)
insert='INSERT OR IGNORE INTO exercises(id,name,measurement,equipment,archived,muscle) VALUES(?,?,?,?,0,?)'
for id,en,zh,mode,muscle,eq in rows:db.execute(insert,(id,en.replace("\\'","'"),mode,eq,muscle))
assert db.execute('SELECT count(*) FROM exercises').fetchone()[0]==583
id=rows[0][0];db.execute('UPDATE exercises SET archived=1,favorite=1 WHERE id=?',(id,))
for id2,en,zh,mode,muscle,eq in rows:db.execute(insert,(id2,zh,mode,eq,muscle))
assert db.execute('SELECT count(*) FROM exercises').fetchone()[0]==583
assert db.execute('SELECT archived,favorite,name FROM exercises WHERE id=?',(id,)).fetchone()==(1,1,rows[0][1])
print('PASS SQLite catalog insert, idempotence and archived/favorite preservation')
# Atomic preference and metric transaction using the existing Schema 5 tables.
key='sleep_log_v1'; pref='INSERT INTO preferences(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value'
state={'date_policy':'bedtime_v2','active':'2026-12-10T15:00:00Z','active_day':'2026-12-10','sessions':[]};db.execute(pref,(key,json.dumps(state)))
db.execute('BEGIN IMMEDIATE');db.execute('INSERT INTO daily_metrics(day,sleep) VALUES(?,?)',('2026-12-10',8))
state={'date_policy':'bedtime_v2','active':None,'active_day':None,'sessions':[{'start':'2026-12-10T15:00:00Z','end':'2026-12-10T23:00:00Z','day':'2026-12-10'}]};db.execute(pref,(key,json.dumps(state)));db.execute('COMMIT')
assert json.loads(db.execute('SELECT value FROM preferences WHERE key=?',(key,)).fetchone()[0])==state
assert db.execute('SELECT sleep FROM daily_metrics WHERE day=?',('2026-12-10',)).fetchone()[0]==8
print('PASS sleep preference + daily metric transaction and readback (SQL simulation)')
