const test = require("node:test");
const assert = require("node:assert/strict");
require("../js/services/secure-cloud-restore.js");

const userId = "11111111-1111-4111-8111-111111111111";
const coupleId = "22222222-2222-4222-8222-222222222222";
const fingerprint = "A".repeat(64);
let backup, identity, stored, vaultInstalled, unlocked, account, publicKey;
function setup() {
  backup = { user_id:userId, key_version:1, vault:{version:1,passwordEnvelope:{},recoveryEnvelope:{}}, encrypted_private_key:{ciphertext:"opaque"} };
  identity = { version:1, curve:"P-256", userId, privateKey:{kty:"EC",crv:"P-256",d:"private",x:"x",y:"y"}, publicKey:{kty:"EC",crv:"P-256",x:"x",y:"y"}, fingerprint };
  stored = null; vaultInstalled = null; unlocked = false; account = {id:userId,is_anonymous:false,identities:[{provider:"google"}]}; publicKey = fingerprint;
  globalThis.CCKeyVault = {
    unlockWithRecovery:async(code)=>{ if(code!=="valid-recovery-code")throw new Error("Código inválido"); return new Uint8Array(32); },
    changeMasterPassword:async()=>({version:1,algorithm:"AES-GCM-256"}),
    replacePasswordEnvelope:(v,e)=>({...v,passwordEnvelope:e})
  };
  globalThis.CCSecureVault = {
    hasVault:()=>false,
    installRecoveredVault:(v)=>{vaultInstalled=structuredClone(v);},
    lock:()=>{unlocked=false;}
  };
  globalThis.CCSecureStorage = {
    isUnlocked:()=>unlocked,
    unlock:async()=>{unlocked=true;},
    decryptFromCloud:async()=>structuredClone(identity),
    get:async()=>stored,
    put:async(id,value)=>{stored={id,...structuredClone(value)};},
    remove:async()=>{stored=null;}
  };
  globalThis.CCEcdh = { getPublicKeyFingerprint:async()=>fingerprint };
  globalThis.restoreClient = {
    auth:{getUser:async()=>({data:{user:account},error:null})},
    from(table) {
      if(table==="user_crypto_private_keys")return {select(){return this;},eq(){return this;},maybeSingle:async()=>({data:backup,error:null})};
      if(table==="couple_members")return {select(){return this;},eq(){return this;},is(){return this;},limit:async()=>({data:[{couple_id:coupleId}],error:null})};
      if(table==="couple_member_public_keys")return {select(){return this;},eq(){return this;},maybeSingle:async()=>({data:{user_id:userId,key_version:1,curve:"P-256",public_key:identity.publicKey,fingerprint:publicKey},error:null})};
      throw new Error("Tabela inesperada: "+table);
    }
  };
}
test("restaura backup com conta, código e impressão digital válidos",async()=>{
  setup();
  const result=await CCSecureCloudRestore.restore(restoreClient,"valid-recovery-code","Senha-mestra-nova-2026");
  assert.equal(result.restored,true);
  assert.equal(result.userId,userId);
  assert.equal(stored.userId,userId);
  assert.equal(vaultInstalled.passwordEnvelope.algorithm,"AES-GCM-256");
  assert.equal(unlocked,true);
});
test("bloqueia sessão anônima sem consultar nem gravar identidade",async()=>{
  setup(); account.is_anonymous=true; account.identities=[];
  await assert.rejects(CCSecureCloudRestore.restore(restoreClient,"valid-recovery-code","Senha-mestra-nova-2026"),/mesma conta Google/);
  assert.equal(stored,null); assert.equal(vaultInstalled,null);
});
test("código incorreto não instala cofre nem identidade",async()=>{
  setup();
  await assert.rejects(CCSecureCloudRestore.restore(restoreClient,"wrong-code","Senha-mestra-nova-2026"),/Código inválido/);
  assert.equal(stored,null); assert.equal(vaultInstalled,null);
});
test("bloqueia impressão digital divergente e mantém o aparelho sem cofre",async()=>{
  setup(); publicKey="B".repeat(64);
  await assert.rejects(CCSecureCloudRestore.restore(restoreClient,"valid-recovery-code","Senha-mestra-nova-2026"),/não corresponde/);
  assert.equal(stored,null); assert.equal(vaultInstalled,null); assert.equal(unlocked,false);
});
test("não sobrescreve cofre já existente",async()=>{
  setup(); CCSecureVault.hasVault=()=>true;
  await assert.rejects(CCSecureCloudRestore.restore(restoreClient,"valid-recovery-code","Senha-mestra-nova-2026"),/já possui um cofre/);
});

test("rejeita registro de backup que não pertence à conta autenticada",async()=>{
  setup(); backup.user_id="33333333-3333-4333-8333-333333333333";
  await assert.rejects(CCSecureCloudRestore.restore(restoreClient,"valid-recovery-code","Senha-mestra-nova-2026"),/Não foi encontrado um backup/);
  assert.equal(stored,null); assert.equal(vaultInstalled,null);
});
test("preserva identidade local preexistente sem sobrescrevê-la",async()=>{
  setup(); stored={version:1,userId,privateKey:{d:"local"},fingerprint:"LOCAL"};
  await assert.rejects(CCSecureCloudRestore.restore(restoreClient,"valid-recovery-code","Senha-mestra-nova-2026"),/Já existe uma identidade criptográfica local/);
  assert.equal(stored.privateKey.d,"local"); assert.equal(vaultInstalled,null); assert.equal(unlocked,false);
});
test("remove identidade parcial se a instalação do cofre falhar",async()=>{
  setup(); CCSecureVault.installRecoveredVault=()=>{throw new Error("Falha ao gravar cofre");};
  await assert.rejects(CCSecureCloudRestore.restore(restoreClient,"valid-recovery-code","Senha-mestra-nova-2026"),/Falha ao gravar cofre/);
  assert.equal(stored,null); assert.equal(unlocked,false);
});
