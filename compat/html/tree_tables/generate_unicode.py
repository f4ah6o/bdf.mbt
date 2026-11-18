"""Generate Go Unicode 15.0.0 simple lower/fold tables without network."""
import hashlib,os,subprocess,tempfile
from pathlib import Path
base=Path(__file__).resolve().parent
root=base.parents[2]
goroot=Path(subprocess.check_output(['go','env','GOROOT'],text=True).strip())
source=goroot/'src/unicode/tables.go'
expected=(base/'unicode-tables.sha256').read_text().split()[0]
assert hashlib.sha256(source.read_bytes()).hexdigest()==expected,'Go Unicode tables changed'
with tempfile.TemporaryDirectory(prefix='htmlro-unicode-') as temp:
 p=Path(temp)/'main.go';p.write_bytes((base/'unicode.go.txt').read_bytes())
 env=dict(os.environ,GO111MODULE='off',GOPROXY='off',GOSUMDB='off',GOTOOLCHAIN='local')
 output=subprocess.check_output(['go','run',p],env=env)
 assert b'Go unicode 15.0.0 ' in output
 (root/'encoding/htmlro/tree_unicode.mbt').write_bytes(output)
