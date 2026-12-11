#!/usr/bin/env python3
"""SQLite-only checks of literal query SQL; no Dart/Flutter runtime claims."""
from verify_schema import connection, migrate, ROOT
import re
src=(ROOT/'lib/features/wellness/data/wellness_repository.dart').read_text()
db=connection();migrate(db,0,5)
for row in [('a','2026-12-08','Breakfast','Rice',200,4,45,0),('b','2026-12-08','Lunch','Milk',100,7,10,3),('c','2026-12-09','Breakfast','rice',200,4,45,0),('d','2026-12-09','Lunch','Rice',300,6,67,0)]:
    db.execute('INSERT INTO food_entries VALUES(?,?,?,?,?,?,?,?)',row)
recent=re.search(r"'''(SELECT f\.\* FROM food_entries f.*?)'''",src,re.S).group(1)
assert [r[0] for r in db.execute(recent,[150])]==['d','c','b']
assert [r[0] for r in db.execute(recent,[1])]==['d']
print('PASS v0.4 recent-food query deduplicates equal snapshots and preserves distinct portions')
calorie=re.search(r"'(SELECT day,SUM\(kcal\).*?ORDER BY day)'",src).group(1)
assert db.execute(calorie,['2026-12-09','2026-12-10']).fetchall()==[('2026-12-09',500)]
assert db.execute(calorie,['2026-12-08','2026-12-10']).fetchall()==[('2026-12-08',300),('2026-12-09',500)]
print('PASS v0.4 calorie history groups recorded days and omits missing dates')
# Simulate copy on SQLite using same INSERT shape, not the Dart transaction itself.
db.execute('BEGIN IMMEDIATE')
try:
    src_rows=db.execute('SELECT * FROM food_entries WHERE day=? AND meal=?',['2026-12-08','Breakfast']).fetchall()
    for row in src_rows: db.execute('INSERT INTO food_entries VALUES(?,?,?,?,?,?,?,?)',('new-'+row[0],'2026-12-10',*row[2:]))
    db.execute('COMMIT')
except Exception: db.execute('ROLLBACK');raise
assert db.execute('SELECT day,kcal FROM food_entries WHERE id=?',['a']).fetchone()==('2026-12-08',200)
assert db.execute('SELECT day,kcal FROM food_entries WHERE id=?',['new-a']).fetchone()==('2026-12-10',200)
print('PASS v0.4 SQLite copy fixture preserves original and creates separate identity (simulation, not Dart execution)')
