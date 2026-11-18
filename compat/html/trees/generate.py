"""Execute hash-pinned upstream htmlro tree parser. No network or MoonBit oracle."""
import gzip, hashlib, json, os, shutil, subprocess, sys, tempfile
from pathlib import Path
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[2]
SOURCES=json.loads((HERE/'sources.json').read_text())
up=Path(sys.argv[1])/'encoding/htmlro'
dep=Path(sys.argv[2]) if len(sys.argv)>2 else Path.home()/'go/pkg/mod/golang.org/x/net@v0.62.0'
with tempfile.TemporaryDirectory(prefix='htmlro-tree-oracle-') as tmp:
    tmp=Path(tmp); package=tmp/'src/oracle'; package.mkdir(parents=True)
    for origin,base,dest in [('upstream',up,package),('x_net',dep,tmp/'src/golang.org/x/net')]:
        for name,sha in SOURCES[origin].items():
            data=(base/name).read_bytes()
            if hashlib.sha256(data).hexdigest()!=sha: raise SystemExit(f'hash mismatch {origin}/{name}')
            target=dest/name; target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(data)
    shutil.copyfile(HERE/'oracle_test.go.txt',package/'oracle_test.go')
    env=dict(os.environ,GO111MODULE='off',GOPATH=str(tmp),GOTOOLCHAIN='local',GOPROXY='off',GOSUMDB='off',FIXTURE_OUTPUT=str(tmp/'result.json'))
    subprocess.run(['go','test','-run','^TestTreeOracle$','-count=1'],cwd=package,env=env,check=True)
    raw=(tmp/'result.json').read_bytes()
(HERE/'fixtures.json.gz').write_bytes(gzip.compress(raw,mtime=0))
cases=json.loads(raw)
manifest={'upstream_commit':'a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22','x_net':'v0.62.0','cases':len(cases),'skipped':[{'id':c['id'],'input':c['input'],'reason':c['skip']} for c in cases if c['skip']], 'suite_matches':sum(c.get('suite_match') is True for c in cases),'errors':sum(bool(c['error']) for c in cases),'fixtures_uncompressed_sha256':hashlib.sha256(raw).hexdigest()}
(HERE/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
print(json.dumps({k:v for k,v in manifest.items() if k!='skipped'}));print('skip count',len(manifest['skipped']))

import re
def b(data): return 'b"'+''.join('\\x%02x'%x for x in data)+'"'
def s(text): return json.dumps(text,ensure_ascii=False)
def expected(data):
    # Lossless space-run encoding keeps deep-tree dumps small in generated source.
    parts=[]; pos=0; pending=0
    for m in re.finditer(b' {8,}',data):
        parts.append((pending,data[pos:m.start()]));pending=m.end()-m.start();pos=m.end()
    parts.append((pending,data[pos:]))
    return '['+', '.join(f'({n}, {b(v)})' for n,v in parts)+']'
output=(HERE/'helper.mbt.txt').read_text()
invalid=[]
for i,c in enumerate(cases):
    if c['skip']: continue
    data=bytes.fromhex(c['input'])
    error={'':'None','html: token exceeds MaxBufferBytes':'Some(TokenTooLarge)','html: elements nest deeper than MaxDepth':'Some(TooDeep)'}.get(c['error'])
    if error is None: raise ValueError(c['error'])
    try: data.decode('utf8')
    except UnicodeDecodeError: error='Some(InvalidUtf8)';invalid.append(c['id'])
    context='None' if not c['context'] else f'Some({s(c["context"])})'
    dump=bytes.fromhex(c['dump']) if error=='None' else b''
    output+='\n///|\ntest '+s(f'upstream tree oracle {i}: '+c['id'])+' {\n'
    output+=f'  tree_oracle_check({b(data)}, {context}, {str(c["fragment"]).lower()}, {str(c["scripting"]).lower()}, {c["depth"]}, {c["limit"]}, {error}, {expected(dump)})\n}}\n'
(ROOT/'encoding/htmlro/tree_fixtures_wbtest.mbt').write_text(output)
manifest['invalid_utf8_contract_differences']=invalid
manifest['generated_tests']=len(cases)-len(manifest['skipped'])
manifest['moonbit_sha256']=hashlib.sha256(output.encode()).hexdigest()
(HERE/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
