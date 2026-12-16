const test = require("node:test");
const assert = require("node:assert/strict");

const values = new Map();
globalThis.localStorage = {
  get length() { return values.size; },
  key(index) { return Array.from(values.keys())[index] || null; },
  getItem(key) { return values.has(key) ? values.get(key) : null; },
  setItem(key, value) { values.set(key, String(value)); },
  removeItem(key) { values.delete(key); }
};
globalThis.CCKeyVault = {};
globalThis.CCSecureStorage = {
  isUnlocked: () => true,
  get: async () => null
};
require("../js/services/secure-vault.js");

test("inicialização segura: API expõe verificação de migração usada pelo bootstrap", async () => {
  assert.equal(typeof globalThis.CCSecureVault.migrationNeeded, "function");
  assert.equal(await globalThis.CCSecureVault.migrationNeeded(), false);
  values.set("ciclo-v1", JSON.stringify({ alerts: [] }));
  assert.equal(await globalThis.CCSecureVault.migrationNeeded(), true);
});
