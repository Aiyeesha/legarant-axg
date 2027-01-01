// Contrôles sans dépendance : droits de l'utilisateur d'intégration et fichiers Postman.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.join(__dirname, '..');
const permissionSet = fs.readFileSync(
  path.join(root, 'salesforce/force-app/main/default/permissionsets/INTG_API_Policies_CRUD.permissionset-meta.xml'), 'utf8');

test('Permission Set : seul ApiEnabled est accordé comme droit système', () => {
  const names = [...permissionSet.matchAll(/<userPermissions>[\s\S]*?<name>(\w+)<\/name>/g)].map(m => m[1]);
  assert.deepEqual(names, ['ApiEnabled']);
});

test('Permission Set : aucune suppression, aucun accès « voir/modifier tout »', () => {
  assert.doesNotMatch(permissionSet, /<(allowDelete|viewAllRecords|modifyAllRecords)>true/);
});

test('Permission Set : écriture limitée à Account, Contact et Contract', () => {
  const editable = [...permissionSet.matchAll(/<objectPermissions>([\s\S]*?)<\/objectPermissions>/g)]
    .filter(m => /<allowEdit>true/.test(m[1]))
    .map(m => m[1].match(/<object>(\w+)</)[1]);
  assert.deepEqual(editable.sort(), ['Account', 'Contact', 'Contract']);
});

const dir = path.join(root, 'postman');
for (const file of fs.readdirSync(dir).filter(f => f.endsWith('.json'))) {
  test(`Postman : ${file}`, () => {
    const json = JSON.parse(fs.readFileSync(path.join(dir, file), 'utf8'));
    for (const v of [...(json.values || []), ...(json.variable || [])]) {
      if (/secret|password|token$|client_id|api_key/.test(v.key || '')) assert.equal(v.value, '', `${v.key} doit rester vide`);
    }
    const scripts = item => [item, ...(item.item || []).flatMap(scripts)];
    for (const item of scripts(json)) for (const e of item.event || []) {
      assert.doesNotThrow(() => new Function('pm', (e.script.exec || []).join('\n')), `${item.name} : script invalide`);
    }
  });
}
