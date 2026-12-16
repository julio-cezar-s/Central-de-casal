const test = require("node:test");
const assert = require("node:assert/strict");
const { webcrypto } = require("node:crypto");

globalThis.crypto = webcrypto;
globalThis.CryptoKey = webcrypto.CryptoKey;

require("../js/services/crypto.js");

const store = new Map();
const clone = value => JSON.parse(JSON.stringify(value));
globalThis.CCSecureStorage = {
  isUnlocked: () => true,
  put: async (id, value) => store.set(id, clone(value)),
  get: async id => store.has(id) ? clone(store.get(id)) : null
};
require("../js/services/secure-quiz-answers.js");
const quiz = globalThis.CCSecureQuizAnswers;

const coupleId = "11111111-1111-4111-8111-111111111111";
const quizId = "22222222-2222-4222-8222-222222222222";
const responderId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const creatorId = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";

test("resposta de quiz: permanece privada e só o respondente abre localmente", async () => {
  const answers = { q1: "resposta íntima", q2: "não compartilhar ainda" };
  const envelope = await quiz.createPrivateAnswer(coupleId, quizId, responderId, answers);
  assert.equal(envelope.shared_key_envelope, null);
  assert.equal(JSON.stringify(envelope).includes("resposta íntima"), false);
  assert.deepEqual(await quiz.openPrivateAnswer(coupleId, quizId, responderId, envelope), answers);
  await assert.rejects(
    quiz.openPrivateAnswer(coupleId, quizId, creatorId, envelope),
    /chave privada desta resposta não está disponível/
  );
});

test("resposta de quiz: compartilhamento explícito cria envelope só para o criador", async () => {
  const answers = { q1: "resposta compartilhada" };
  const envelope = await quiz.createPrivateAnswer(coupleId, quizId, responderId, answers);
  const wrappingRaw = await globalThis.CCCrypto.generateDataKey();
  const wrappingKey = await globalThis.CCCrypto.importDataKey(wrappingRaw);
  const shared = await quiz.shareAnswer(coupleId, quizId, responderId, creatorId, envelope, wrappingKey);
  assert.equal(shared.sender_id, responderId);
  assert.equal(shared.recipient_id, creatorId);
  assert.equal(JSON.stringify(shared).includes("resposta compartilhada"), false);
  assert.deepEqual(
    await quiz.openSharedAnswer(coupleId, quizId, responderId, creatorId, envelope, shared, wrappingKey),
    answers
  );
  assert.deepEqual(await quiz.openPrivateAnswer(coupleId, quizId, responderId, envelope), answers);
  await assert.rejects(
    quiz.openSharedAnswer(coupleId, quizId, responderId, responderId, envelope, shared, wrappingKey),
    /não corresponde/
  );
});

test("resposta de quiz: alteração no envelope de compartilhamento invalida a chave", async () => {
  const envelope = await quiz.createPrivateAnswer(coupleId, quizId, responderId, { q1: "segredo" });
  const raw = await globalThis.CCCrypto.generateDataKey();
  const key = await globalThis.CCCrypto.importDataKey(raw);
  const shared = await quiz.shareAnswer(coupleId, quizId, responderId, creatorId, envelope, key);
  const changed = { ...shared, recipient_id: responderId };
  await assert.rejects(
    quiz.openSharedAnswer(coupleId, quizId, responderId, creatorId, envelope, changed, key),
    /não corresponde/
  );
});
