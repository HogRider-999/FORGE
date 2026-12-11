#!/usr/bin/env python3
"""Lightweight source sanity checks; this is not the Dart analyzer."""
import pathlib,re
root=pathlib.Path(__file__).resolve().parents[1]
files=list((root/'lib').rglob('*.dart'))+list((root/'test').rglob('*.dart'))
for p in files:
    source=p.read_text(); stack=[]; i=0; quote=None; line=1
    for target in re.findall(r"(?:import|part)\s+'([^']+)'",source):
        if ':' not in target: assert (p.parent/target).exists(), (p,target)
    while i<len(source):
        c=source[i]
        if c=='\n':line+=1
        if quote:
            if c=='\\':i+=2;continue
            if source.startswith(quote,i):i+=len(quote);quote=None;continue
        elif source.startswith('//',i):
            e=source.find('\n',i);i=len(source) if e<0 else e;continue
        elif source.startswith('/*',i):
            e=source.find('*/',i+2);assert e>=0,(p,line);line+=source[i:e].count('\n');i=e+2;continue
        elif c in ('"',"'"):
            quote=c*3 if source.startswith(c*3,i) else c;i+=len(quote);continue
        elif c in '([{':stack.append((c,line))
        elif c in ')]}':
            assert stack and stack[-1][0]=={')':'(',']':'[','}':'{'}[c],(p,line,stack[-5:]);stack.pop()
        i+=1
    assert not stack and quote is None,(p,stack[-5:],quote)
print(f'PASS relative import targets and approximate delimiter scan ({len(files)} Dart files)')
print('NOTE: cannot verify Dart grammar, types, Flutter API compatibility, layout or runtime.')
