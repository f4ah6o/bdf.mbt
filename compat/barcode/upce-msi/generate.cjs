// Independent synthetic vectors from pinned BWIPP, never candidate output.
const fs = require('node:fs'), crypto = require('node:crypto'), assert = require('node:assert/strict'), path = require('node:path');
const packageDir = path.resolve(process.env.BWIP_JS_DIR || '_scratch/bwip-oracle/node_modules/bwip-js');
const oracle = { "package": "bwip-js", "version": "4.7.0", "gitHead": "9fcad9f9f5218b543651f28cd57cd185938544f4", "integrity": "sha512-b7oQcgbWUl8rpcZayQ32SQrBCNteiZFuLkimKKBRlPwIHCeUN2VNeUE3HCMYShe04Evxd+ucS9uUAOsvNKjQbA==", "rawSha256": "81606ecc0f2ce69112495700ac902f0ef26b19167cd4fded6250feac7c9b3fac", "license": "MIT; BWIPP embedded separately licensed, preserve LICENSE" };
assert.equal(JSON.parse(fs.readFileSync(path.join(packageDir, 'package.json'))).version, oracle.version);
const modulePath = path.join(packageDir, 'dist/bwip-js-node.js');
assert.equal(crypto.createHash('sha256').update(fs.readFileSync(modulePath)).digest('hex'), oracle.rawSha256, 'pinned oracle source differs');
const b = require(modulePath);
const rows = [];
function raw(kind, text) { let r = b.raw({ bcid: kind, text, includecheck: false })[0]; return r.sbs.map((n, i) => (i % 2 ? '0' : '1').repeat(n)).join(''); }
const checks = new Set(), branches = new Set();
for (let ns = 0; ns < 2; ns++)
    for (let last = 0; last < 10; last++)
        for (let prefix of ['00000', '00001', '01234', '12345', '23456', '45678', '98765', '99999']) {
            const body = prefix + last, input = ns + body, bits = raw('upce', input);
            let valid = [];
            for (let c = 0; c < 10; c++) {
                try {
                    assert.equal(raw('upce', input + c), bits);
                    valid.push(c);
                }
                catch { }
            }
            assert.equal(valid.length, 1);
            checks.add(valid[0]);
            branches.add(last);
            rows.push({ kind: 'upce', input, normalized: input + valid[0], modules: bits });
            rows.push({ kind: 'upce', input: input + valid[0], normalized: input + valid[0], modules: bits });
            if (ns === 0)
                rows.push({ kind: 'upce', input: body, oracleInput: input, normalized: input + valid[0], modules: bits, adapter: '6-digit shared shorthand: prefix number system 0; BWIPP requires 7/8' });
        }
for (let input of ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '00', '0123456789', '1234567', '9876543210', '111111', '99999999', '1'.repeat(128), '1234567890'.repeat(25)])
    rows.push({ kind: 'msi', input, normalized: input, modules: raw('msi', input), options: { includecheck: false } });
const invalid = [];
for (let kind of ['upce', 'msi'])
    for (let input of ['', 'a', '１２３４５６', '12a3456', ' 0123456', '0123456 ', '0123456\n', '\u00000123456', ...(kind === 'upce' ? ['01234', '2012345', '9012345', '01234560', '012345678'] : [])]) {
        try {
            invalid.push({ kind, input, oracleAccepted: true, modules: raw(kind, input) });
        }
        catch (e) {
            invalid.push({ kind, input, oracleAccepted: false, error: String(e) });
        }
    }
const out = { oracle, coverage: { upceLastDigits: [...branches], upceChecks: [...checks].sort(), valid: rows.length, invalid: invalid.length }, rows, invalid };
fs.writeFileSync(path.join(__dirname, 'oracle.json'), JSON.stringify(out, null, 2) + '\n');
console.log(out.coverage);
