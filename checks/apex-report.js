// Résume le JSON de « sf project deploy start --dry-run --json » et échoue si un test échoue.
const fs = require('node:fs');

const list = x => (x ? [].concat(x) : []);
let json;
try {
  const text = fs.readFileSync(process.argv[2], 'utf8');
  json = JSON.parse(text.slice(text.indexOf('{')));
} catch {
  console.error('Résultat illisible : la simulation ne s\'est pas terminée.');
  process.exit(1);
}

const result = json.result || {};
const tests = result.details?.runTestResult || {};
const out = [];
for (const f of list(result.details?.componentFailures)) out.push(`- ❌ ${f.fullName} : ${f.problem}`);
for (const f of list(tests.failures)) out.push(`- ❌ ${f.name}.${f.methodName} : ${f.message}`);

const run = Number(tests.numTestsRun || 0);
const failed = Number(tests.numFailures || 0);
let lines = 0, missed = 0;
const rows = list(tests.codeCoverage).map(c => {
  const total = Number(c.numLocations), no = Number(c.numLocationsNotCovered);
  lines += total; missed += no;
  return `| ${c.name} | ${total ? Math.round(100 * (1 - no / total)) : 100} % |`;
}).sort();
if (rows.length) out.push('', '| Classe ou trigger | Couverture |', '| --- | --- |', ...rows);

const coverage = lines ? Math.round(100 * (1 - missed / lines)) : 0;
const ok = json.status === 0 && result.checkOnly === true && run > 0 && failed === 0;
if (!ok && !out.length) out.push(`- ❌ ${json.message || result.errorMessage || result.status || 'échec sans détail'}`);
const summary = [`## Tests Apex : ${run - failed} sur ${run} réussis, ${coverage} % de couverture`, '', ...out].join('\n');
console.log(summary);
if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, summary + '\n');
process.exit(ok ? 0 : 1);
