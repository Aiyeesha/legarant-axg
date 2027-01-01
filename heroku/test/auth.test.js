// Vérifie que toutes les routes de données exigent la clé API.
// Aucune base réelle : DATABASE_URL pointe vers un port fermé, donc une requête
// qui passe la garde répond 500 (ou 400), jamais 401/503.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const path = require('node:path');

const KEY = 'cle-de-test';
const SFID = '001000000000001AAA';
const ROUTES = [
  ['GET', '/account/1/status'],
  ['GET', '/contact/1/status'],
  ['GET', '/contract/1/status'],
  ['GET', '/contact/test%40example.com'],
  ['GET', `/account/${SFID}/contacts`],
  ['GET', `/contract/${SFID}`],
  ['GET', '/products'],
  ['GET', `/orders/${SFID}`],
  ['POST', '/account'],
  ['POST', '/register'],
  ['POST', '/contract'],
  ['PATCH', `/account/${SFID}`],
  ['PATCH', `/contact/${SFID}`],
  ['PATCH', `/contract/${SFID}`],
  ['DELETE', `/contact/${SFID}`],
];

async function withServer(port, apiKey, fn) {
  const child = spawn(process.execPath, [path.join(__dirname, '..', 'server.js')], {
    env: { ...process.env, PORT: String(port), API_KEY: apiKey, DATABASE_URL: 'postgres://u:p@127.0.0.1:1/db' },
    stdio: 'ignore',
  });
  const base = `http://127.0.0.1:${port}`;
  try {
    for (let i = 0; ; i++) {
      try { await fetch(`${base}/health`); break; }
      catch (e) { if (i > 50) throw e; await new Promise(r => setTimeout(r, 100)); }
    }
    await fn((method, url, headers = {}) => fetch(base + url, { method, headers }));
  } finally {
    child.kill();
  }
}

test('clé configurée : 401 sans clé ou avec une mauvaise clé, accès avec la bonne', () =>
  withServer(4311, KEY, async (call) => {
    for (const [method, url] of ROUTES) {
      assert.equal((await call(method, url)).status, 401, `${method} ${url} sans clé`);
      assert.equal((await call(method, url, { 'X-Api-Key': 'mauvaise' })).status, 401, `${method} ${url} mauvaise clé`);
      const ok = await call(method, url, { 'X-Api-Key': KEY });
      assert.ok([400, 500].includes(ok.status), `${method} ${url} bonne clé : ${ok.status}`);
    }
  }));

test('clé non configurée : les routes de données sont refusées (503)', () =>
  withServer(4312, '', async (call) => {
    for (const [method, url] of ROUTES) {
      assert.equal((await call(method, url)).status, 503, `${method} ${url}`);
    }
  }));

test('restent publics : /health, la console web et le préflight CORS', () =>
  withServer(4313, KEY, async (call) => {
    assert.equal((await call('GET', '/health')).status, 200);
    assert.equal((await call('GET', '/')).status, 200);
    assert.equal((await call('OPTIONS', '/products')).status, 204);
  }));
