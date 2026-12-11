"""SQL-level validation of catalog v2 -> v3; does not execute Dart."""
from pathlib import Path
from verify_schema import connection, migrate
import re, collections
root=Path(__file__).resolve().parents[1]
s=(root/'lib/features/training/data/exercise_repository.dart').read_text()
rows=re.findall(r"\('([a-f0-9-]+)', '((?:\\'|[^'])*)', '([^']*)', ExerciseMeasurement\.(\w+), '([^']+)', '([^']+)'\)",s)
assert len(rows)==583
assert all(len({r[i].casefold().strip() for r in rows})==583 for i in (0,1,2))
assert {'Archer pull (cable)','Archer pull-up','Archer ring row'} <= {r[1] for r in rows}
db=connection(); migrate(db,0,5)
insert='INSERT OR IGNORE INTO exercises(id,name,measurement,equipment,archived,muscle) VALUES(?,?,?,?,0,?)'
def seed(rs, zh=False):
    existing=db.execute('SELECT id,name FROM exercises').fetchall()
    ids={r[0] for r in existing}; names={' '.join(r[1].lower().split()) for r in existing}
    for id,en,cn,mode,muscle,eq in rs:
        en=en.replace("\\'","'")
        if id in ids or en.lower() in names or cn.lower() in names: continue
        db.execute(insert,(id,cn if zh else en,mode,eq,muscle)); ids.add(id); names.update((en.lower(),cn.lower()))
seed(rows[:375]); old=db.execute('SELECT * FROM exercises ORDER BY id').fetchall()
archived=rows[0][0]; db.execute('UPDATE exercises SET archived=1,favorite=1 WHERE id=?',(archived,))
db.execute(insert,('custom','Archer pull-up','bodyweight','Custom','Back'))
seed(rows,True); seed(rows,True)
assert db.execute('SELECT count(*) FROM exercises').fetchone()[0]==583
assert db.execute('SELECT archived,favorite,name FROM exercises WHERE id=?',(archived,)).fetchone()==(1,1,rows[0][1])
assert db.execute("SELECT id,equipment FROM exercises WHERE name='Archer pull-up'").fetchall()==[('custom','Custom')]
assert all(db.execute('SELECT 1 FROM exercises WHERE id=?',(r[0],)).fetchone() for r in rows[:375])
assert not db.execute('PRAGMA foreign_key_check').fetchall()
print('PASS 583 unique rows; v2 upgrade, existing IDs, custom name collision, favorites, archive and idempotence (SQL simulation)')
