import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {canonical} from './export-audit.mjs';

const [candidate] = process.argv.slice(2);
const {audit_markdown} = await import(pathToFileURL(resolve(candidate)));
const cases = JSON.parse(readFileSync(0, 'utf8'));
for (const {kind, name, profile, path} of cases) {
  const result = canonical(JSON.parse(audit_markdown(readFileSync(path), profile)));
  console.log(JSON.stringify({kind, name, profile, result}));
}
