"""Mocked UCI tests: no actual firewall, network or root access."""
import csv
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
MOCK = '''#!/usr/bin/env python3
import json, os, pathlib, sys
p=pathlib.Path(os.environ['MOCK_STATE']); s=json.loads(p.read_text()); a=sys.argv[1:]
if a and a[0]=='-q': a.pop(0)
cmd=a.pop(0)
if cmd=='show':
    for k,v in s.items():
        if k.startswith(a[0]+'.'): print(k+'='+ (v if k.count('.')==1 else repr(v)))
elif cmd=='get':
    if a[0] not in s: sys.exit(1)
    v=s[a[0]]; print(' '.join(v) if isinstance(v,list) else v)
elif cmd=='changes': pass
elif cmd=='set':
    k,v=a[0].split('=',1); s[k]=v
elif cmd=='add_list':
    k,v=a[0].split('=',1); s.setdefault(k,[]).append(v)
elif cmd=='delete':
    if a[0] not in s: sys.exit(1)
    del s[a[0]]
elif cmd=='commit': pass
elif cmd=='revert': pass
else: sys.exit(2)
p.write_text(json.dumps(s))
'''

class CoreTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        d=self.d=Path(self.tmp.name); self.state=d/'state.json'
        self.state.write_text(json.dumps({'firewall.z1':'zone','firewall.z1.name':'lan','firewall.z2':'zone','firewall.z2.name':'wan','arcgeo.main.pc':'192.168.1.100','arcgeo.main.mac':'02:00:00:00:00:01','arcgeo.main.src':'lan','arcgeo.main.dest':'wan'}))
        self.env=dict(os.environ, PATH=str(d)+os.pathsep+os.environ['PATH'], MOCK_STATE=str(self.state))
        self.write('uci',MOCK)
        self.write('wget','#!/bin/sh\n[ "${FAIL_FETCH:-0}" = 0 ] || exit 1\nprintf \'{}\' > "$3"\n')
        self.write('jsonfilter', '''#!/bin/sh
case "$4" in
 *ipv4Prefix*) case "$4" in *europe-west1*) printf '%s\\n' '34.76.0.0/14' '34.156.0.0/16';; *europe-north1*) echo '34.88.0.0/16';; esac;;
 *) printf '%s\\n' 'europe-west1' 'europe-north1' 'global';;
esac
''')
        self.write('reload','#!/bin/sh\nexit 0\n')
        (d/'firewall').write_text('# mock configuration\n')
        s=(ROOT/'router/arc-geo').read_text().replace('/etc/arc-geo-regions',str(ROOT/'router/arc-geo-regions')).replace('/etc/config/firewall',str(d/'firewall')).replace('/etc/init.d/firewall reload',str(d/'reload')).replace('/tmp/arc-',str(d/'arc-'))
        self.write('core',s)
    def write(self,name,text):
        p=self.d/name;p.write_text(text);p.chmod(0o755)
    def run_core(self,*args,ok=True,**env):
        with tempfile.TemporaryFile(mode='w+') as out, tempfile.TemporaryFile(mode='w+') as err:
            r=subprocess.run(['sh',str(self.d/'core'),*args],stdout=out,stderr=err,text=True,env={**self.env,**env},timeout=60)
            out.seek(0); err.seek(0); stdout=out.read(); stderr=err.read()
        self.assertEqual(r.returncode==0,ok,stdout+stderr);return stdout
    def test_region_names(self):
        s=self.run_core('regions','europe');self.assertIn('Belgium',s);self.assertIn('Finland',s);self.assertNotIn('global',s)
    def test_scope_and_off(self):
        self.run_core('be','on');self.run_core('fi','on')
        state=json.loads(self.state.read_text());k='firewall.arc_geo_europe_west1.'
        for key,val in {'src':'lan','dest':'wan','src_ip':'192.168.1.100','src_mac':'02:00:00:00:00:01','proto':'udp','dest_port':'7600','family':'ipv4','target':'REJECT','enabled':'1','dest_ip':['34.76.0.0/14','34.156.0.0/16']}.items(): self.assertEqual(state[k+key],val)
        self.assertIn('BLOCKED',self.run_core('status'));self.run_core('be','off');self.run_core('off');state=json.loads(self.state.read_text());self.assertEqual(state[k+'enabled'],'0');self.assertEqual(state['firewall.arc_geo_europe_north1.enabled'],'0');self.assertEqual(state['firewall.z1.name'],'lan')
    def test_invalid_does_not_mutate(self):
        before=self.state.read_text();self.run_core('global','on',ok=False);self.run_core('missing-region','on',ok=False);self.run_core('be','on',ok=False,FAIL_FETCH='1');self.assertEqual(self.state.read_text(),before)
    def test_list_readonly(self):
        before=self.state.read_text();self.assertIn('34.76.0.0/14',self.run_core('be','list'));self.assertEqual(before,self.state.read_text())
    def test_region_database(self):
        rows=[x.split('|') for x in (ROOT/'router/arc-geo-regions').read_text().splitlines()];self.assertEqual(len(rows),47);self.assertEqual(len({x[0] for x in rows}),47);self.assertEqual(len({x[1] for x in rows}),47)
        with (ROOT/'windows/regions.csv').open(encoding='utf-8-sig') as f: win=list(csv.DictReader(f))
        self.assertEqual({(x[0],x[1],x[2]) for x in rows},{(x['Code'],x['Shortcut'],x['Location']) for x in win});self.assertTrue(all(not x['MedianMs'] for x in win))

if __name__=='__main__': unittest.main()
