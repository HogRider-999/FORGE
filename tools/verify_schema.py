#!/usr/bin/env python3
"""Run the literal SQLite migration SQL and check backup schema coverage without Flutter."""
import pathlib, re, sqlite3
ROOT=pathlib.Path(__file__).resolve().parents[1]
source=(ROOT/'lib/infrastructure/forge_database.dart').read_text()
validator=(ROOT/'lib/features/backup/data/backup_validation.dart').read_text()
pattern=re.compile(r"db\.execute\(\s*(?:'''(.*?)'''|\"\"\"(.*?)\"\"\"|'([^'\n]*)'|\"([^\"\n]*)\")\s*,?\s*\)",re.S)
statements=[next(x for x in m.groups() if x is not None) for m in pattern.finditer(source[:source.index('return ForgeDatabase._(db)')])]
versions={};current=[]
for sql in statements:
    if sql.startswith('PRAGMA foreign_keys') or sql in ('BEGIN IMMEDIATE','COMMIT','ROLLBACK'): continue
    current.append(sql)
    if sql.startswith('PRAGMA user_version = '):
        versions[int(sql.rsplit(' ',1)[-1])]=current;current=[]
assert list(versions)==[1,2,3,4,5], list(versions)

def migrate(db, start, end):
    for v in range(start+1,end+1):
        db.execute('BEGIN IMMEDIATE')
        try:
            for sql in versions[v]: db.execute(sql)
            db.execute('COMMIT')
        except Exception:
            db.execute('ROLLBACK');raise

def connection():
    db=sqlite3.connect(':memory:',isolation_level=None);db.execute('PRAGMA foreign_keys=ON');return db

def columns(name):
    body=validator.split('static const '+name+' =',1)[1].split('\n  };',1)[0]
    result={}
    for table,fields in re.findall(r"'([^']+)'\s*:\s*\{([^}]+)\}",body):result[table]={k for k,v in re.findall(r"'([^']+)'\s*:\s*'([^']+)'",fields)}
    return result

def assert_schema(db,name):
    expected=columns(name)
    actual={r[0]:{c[1] for c in db.execute(f'PRAGMA table_info({r[0]})')} for r in db.execute("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'")}
    assert actual==expected,(actual,expected)
    assert db.execute('PRAGMA foreign_key_check').fetchall()==[]

def invalid(db,sql,args):
    try:db.execute(sql,args)
    except sqlite3.IntegrityError:return
    raise AssertionError('Constraint unexpectedly accepted: '+sql)

def fixture(db):
    db.execute("INSERT INTO preferences VALUES('theme','dark')")
    db.execute("INSERT INTO exercises(id,name,measurement,equipment) VALUES('exercise','Bench Press','loadReps','Barbell')")
    db.execute("INSERT INTO programs(id,name,schedule_kind) VALUES('program','Upper lower','weekly')")
    db.execute("INSERT INTO workout_templates(id,program_id,name,position) VALUES('template','program','Upper A',0)")
    db.execute("INSERT INTO template_exercises(id,template_id,exercise_id,position,target_sets) VALUES('item','template','exercise',0,2)")
    db.execute("INSERT INTO schedule_slots(id,program_id,position,weekday,template_id) VALUES('slot','program',0,1,'template')")
    db.execute("INSERT INTO workout_sessions(id,status,started_at_utc,finished_at_utc,template_id,template_name_snapshot,program_id,program_name_snapshot) VALUES('session','finished','2026-12-07T06:00:00Z','2026-12-07T07:00:00Z','template','Upper A','program','Upper lower')")
    db.execute("INSERT INTO session_exercises(id,session_id,exercise_id,position,name_snapshot,measurement_snapshot,equipment_snapshot) VALUES('se','session','exercise',0,'Bench Press','loadReps','Barbell')")
    db.execute("INSERT INTO training_sets(id,session_exercise_id,position,load_kg,repetitions,completed) VALUES('set','se',0,70,8,1)")

db=connection();migrate(db,0,3);assert_schema(db,'_columnsV3');print('PASS fresh v3 schema matches legacy backup columns')
migrate(db,3,4);assert_schema(db,'_columnsV4');fixture(db);print('PASS v3→v4 schema matches legacy backup columns')
legacy=columns('_columnsV4');before={t:db.execute(f"SELECT {','.join(sorted(keys))} FROM {t} ORDER BY rowid").fetchall() for t,keys in legacy.items()}
migrate(db,4,5);assert_schema(db,'_columns');after={t:db.execute(f"SELECT {','.join(sorted(keys))} FROM {t} ORDER BY rowid").fetchall() for t,keys in legacy.items()}
assert before==after;print('PASS v4→v5 preserves every fixture value across 9 legacy tables')
assert db.execute('SELECT target_reps_min,target_reps_max FROM template_exercises').fetchone()==(None,None)
assert db.execute('SELECT set_type,rir,rpe,failure FROM training_sets').fetchone()==('working',None,None,0)
assert db.execute('SELECT favorite,muscle FROM exercises').fetchone()==(0,'')
db.execute("UPDATE template_exercises SET target_reps_min=?,target_reps_max=? WHERE id='item'",(6,8))
invalid(db,"UPDATE template_exercises SET target_reps_min=?,target_reps_max=? WHERE id='item'",(9,6))
invalid(db,"UPDATE template_exercises SET target_reps_min=?,target_reps_max=? WHERE id='item'",(6,None))
db.execute("UPDATE training_sets SET set_type='top',rir=0,rpe=10,failure=1 WHERE id='set'")
invalid(db,"UPDATE training_sets SET rir=2 WHERE id='set'",());invalid(db,"UPDATE training_sets SET rpe=11 WHERE id='set'",())
print('PASS range and set-intensity database constraints')
db.execute('INSERT INTO food_entries VALUES(?,?,?,?,?,?,?,?)',('f1','2026-12-10','Breakfast','Oats',250,10,40,5))
db.execute('INSERT INTO food_entries VALUES(?,?,?,?,?,?,?,?)',('f2','2026-12-10','Lunch','Rice',300,5,65,1))
assert db.execute('SELECT SUM(kcal),SUM(protein),SUM(carbs),SUM(fat) FROM food_entries WHERE day=?',('2026-12-10',)).fetchone()==(550,15,105,6)
invalid(db,'INSERT INTO food_entries VALUES(?,?,?,?,?,?,?,?)',('bad','2026-12-10','Lunch','Invalid',-1,0,0,0))
db.execute('INSERT INTO daily_metrics(day,weight) VALUES(?,?) ON CONFLICT(day) DO UPDATE SET weight=excluded.weight',('2026-12-10',57.7))
db.execute('INSERT INTO daily_metrics(day,sleep) VALUES(?,?) ON CONFLICT(day) DO UPDATE SET sleep=excluded.sleep',('2026-12-10',8))
assert db.execute('SELECT weight,sleep FROM daily_metrics').fetchone()==(57.7,8)
invalid(db,'UPDATE daily_metrics SET sleep=25',());print('PASS food totals, constraints and independent daily metric upsert')
fresh=connection();migrate(fresh,0,5);assert_schema(fresh,'_columns');print('PASS fresh v5 schema matches all backup columns')
# Exercise the same table/column order used by the Dart exporter/restorer with a real SQLite round trip.
expected=columns('_columns')
for table,keys in expected.items():
    ordered=sorted(keys);rows=db.execute(f"SELECT {','.join(ordered)} FROM {table}").fetchall()
    fresh.executemany(f"INSERT INTO {table} ({','.join(ordered)}) VALUES ({','.join('?' for _ in ordered)})",rows)
assert fresh.execute('PRAGMA foreign_key_check').fetchall()==[]
for table,keys in expected.items():
    ordered=','.join(sorted(keys));assert fresh.execute(f'SELECT {ordered} FROM {table} ORDER BY rowid').fetchall()==db.execute(f'SELECT {ordered} FROM {table} ORDER BY rowid').fetchall(),table
print('PASS SQLite logical snapshot/restore order for all v5 tables')
print('NOTE: SQL integration checks only; Dart backup ZIP/hash implementation and Flutter UI were not executed.')
