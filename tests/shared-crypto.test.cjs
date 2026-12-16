const test = require("node:test");
const assert = require("node:assert/strict");
const { webcrypto } = require("node:crypto");

globalThis.crypto = webcrypto;
globalThis.CryptoKey = webcrypto.CryptoKey;

require("../js/services/crypto.js");
require("../js/services/shared-crypto.js");

const shared = globalThis.CCSharedCrypto;

test("criptografia compartilhada: registros e quizzes ficam vinculados ao casal, ID e época", async () => {
  const key = await globalThis.CCCrypto.generateDataKey();
  const coupleId = "couple-test-01";
  const recordId = shared.createOpaqueId();
  const content = { type: "note", data: { text: "conteúdo privado", date: "2026-12-16" } };

  const envelope = await shared.encryptRecord(key, coupleId, recordId, 1, content);
  assert.equal(envelope.format, "cc-e2ee-v1");
  assert.equal(envelope.epoch, 1);
  assert.equal(JSON.stringify(envelope).includes("conteúdo privado"), false);
  assert.deepEqual(await shared.decryptRecord(key, coupleId, recordId, 1, envelope), content);

  await assert.rejects(
    shared.decryptRecord(key, "other-couple", recordId, 1, envelope),
    /Falha na autenticação/
  );
  await assert.rejects(
    shared.decryptRecord(key, coupleId, "other-record", 1, envelope),
    /Falha na autenticação/
  );
  await assert.rejects(
    shared.decryptRecord(key, coupleId, recordId, 2, envelope),
    /época/i
  );

  const quizId = shared.createOpaqueId();
  const quiz = { title: "Quiz privado", questions: [{ prompt: "Pergunta secreta" }] };
  const quizEnvelope = await shared.encryptQuiz(key, coupleId, quizId, 4, quiz);
  assert.equal(JSON.stringify(quizEnvelope).includes("Pergunta secreta"), false);
  assert.deepEqual(await shared.decryptQuiz(key, coupleId, quizId, 4, quizEnvelope), quiz);
});

test("criptografia compartilhada rejeita formatos e conteúdos inválidos", async () => {
  const key = await globalThis.CCCrypto.generateDataKey();
  await assert.rejects(shared.encryptRecord(key, "couple", "record", 0, { data: 1 }), /época/i);
  await assert.rejects(shared.encryptRecord(key, "couple", "record", 1, []), /objeto/);
  await assert.rejects(shared.decryptQuiz(key, "couple", "quiz", 1, { format: "wrong", epoch: 1 }), /Envelope/);
});
