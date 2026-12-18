// SSH engine for the wasm bridge worker (unit 43). Real SSH
// client+server mirroring lib/ssh_core.ml + lib/ssh_transport.ml
// (the interp implementation): curve25519-sha256 kex, ssh-ed25519
// host key, aes256/128-gcm@openssh.com record layer, password +
// ed25519 publickey userauth, session channel exec, SFTP v3
// client, pending-message server auth state machine. Status codes
// are Ssh_core.status_of_error values (1 invalid, 2 bad handle,
// 3 not found, 4 access denied, 6 io, 7 net, 8 unsupported,
// 9 truncated); ops return {status, ...} instead of throwing.
// Loaded by the bridge worker via require(workerData.sshPath);
// also usable standalone from example peer scripts.
"use strict";
const net = require("node:net");
const fs = require("node:fs");
const crypto = require("node:crypto");

class SshError extends Error {
  constructor(status, msg) { super(msg || ("ssh status " + status)); this.status = status; }
}
const invalid = (m) => new SshError(1, m);
const ioErr = (m) => new SshError(6, m);
const netErr = (m) => new SshError(7, m);
const unsup = (m) => new SshError(8, m);

// ---------- wire codec (ssh_core) ----------
function u32buf(n) { const b = Buffer.alloc(4); b.writeUInt32BE(n >>> 0, 0); return b; }
function strBuf(s) { const b = Buffer.isBuffer(s) ? s : Buffer.from(s, "utf8"); return Buffer.concat([u32buf(b.length), b]); }
function nameListBuf(names) { return strBuf(names.join(",")); }
function mpintBuf(bytes) {
  let i = 0;
  while (i < bytes.length && bytes[i] === 0) i++;
  if (i === bytes.length) return strBuf(Buffer.alloc(0));
  let body = bytes.subarray(i);
  if (body[0] & 0x80) body = Buffer.concat([Buffer.from([0]), body]);
  return strBuf(body);
}
class Reader {
  constructor(buf) { this.buf = buf; this.pos = 0; }
  remaining() { return this.buf.length - this.pos; }
  bytes(n) {
    if (n < 0 || n > this.remaining()) throw invalid("short read");
    const s = this.buf.subarray(this.pos, this.pos + n);
    this.pos += n;
    return s;
  }
  u8() { return this.bytes(1)[0]; }
  u32() { return this.bytes(4).readUInt32BE(0); }
  string() {
    const n = this.u32();
    if (n > 1048576) throw invalid("string too large");
    return this.bytes(n);
  }
  boolean() { return this.u8() !== 0; }
  nameList() {
    const s = this.string().toString("utf8");
    return s === "" ? [] : s.split(",");
  }
  expectEnd() { if (this.remaining() !== 0) throw invalid("trailing bytes"); }
}
const build = (code, parts) => Buffer.concat([Buffer.from([code]), ...parts]);

const OUR_VERSION = "SSH-2.0-ocaml-sci";
const MAX_PACKET = 35000;
const OUR_WINDOW = 2 * 1024 * 1024;
const OUR_MAX_PACKET = 32768;
const EXEC_CAP = 64 * 1024 * 1024;

function paddingLength(blockSize, payloadLen, aead) {
  const block = Math.max(8, blockSize);
  const base = aead ? 1 + payloadLen : 4 + 1 + payloadLen;
  const rem = base % block;
  let pad = rem === 0 ? 0 : block - rem;
  if (pad < 4) pad += block;
  return pad;
}
function encodePacket(payload, aead) {
  const pad = paddingLength(aead ? 16 : 8, payload.length, aead);
  return Buffer.concat([u32buf(1 + payload.length + pad),
                        Buffer.from([pad]), payload,
                        crypto.randomBytes(pad)]);
}

// ---------- crypto prims ----------
const sha256 = (b) => crypto.createHash("sha256").update(b).digest();
function x25519Keypair() {
  const { privateKey, publicKey } = crypto.generateKeyPairSync("x25519");
  const pub = Buffer.from(publicKey.export({ format: "jwk" }).x, "base64url");
  return { privateKey, pub };
}
function x25519Shared(privateKey, peerPub) {
  const peer = crypto.createPublicKey({ format: "jwk",
    key: { kty: "OKP", crv: "X25519", x: peerPub.toString("base64url") } });
  return crypto.diffieHellman({ privateKey, publicKey: peer });
}
const ED_PKCS8_PREFIX = Buffer.from("302e020100300506032b657004220420", "hex");
function edKeyFromSeed(seed) {
  return crypto.createPrivateKey({ format: "der", type: "pkcs8",
    key: Buffer.concat([ED_PKCS8_PREFIX, seed]) });
}
function edPubFromSeed(seed) {
  const pub = crypto.createPublicKey(edKeyFromSeed(seed));
  return Buffer.from(pub.export({ format: "jwk" }).x, "base64url");
}
function edSign(seed, msg) { return crypto.sign(null, msg, edKeyFromSeed(seed)); }
function edVerify(pub, msg, sig) {
  try {
    const key = crypto.createPublicKey({ format: "jwk",
      key: { kty: "OKP", crv: "Ed25519", x: pub.toString("base64url") } });
    return crypto.verify(null, msg, key, sig);
  } catch { return false; }
}
function gcmSeal(cipher, payload) {
  const plain = encodePacket(payload, true);
  const lenStr = plain.subarray(0, 4);
  const body = plain.subarray(4);
  const c = crypto.createCipheriv(
    cipher.key.length === 32 ? "aes-256-gcm" : "aes-128-gcm",
    cipher.key, nonceOf(cipher), { authTagLength: 16 });
  c.setAAD(lenStr);
  const ct = Buffer.concat([c.update(body), c.final()]);
  cipher.counter += 1n;
  return Buffer.concat([lenStr, ct, c.getAuthTag()]);
}
function gcmOpen(cipher, lenStr, ct, tag) {
  const d = crypto.createDecipheriv(
    cipher.key.length === 32 ? "aes-256-gcm" : "aes-128-gcm",
    cipher.key, nonceOf(cipher), { authTagLength: 16 });
  d.setAAD(lenStr);
  d.setAuthTag(tag);
  let body;
  try { body = Buffer.concat([d.update(ct), d.final()]); }
  catch { throw netErr("aes-gcm tag verification failed"); }
  cipher.counter += 1n;
  if (body.length < 5) throw netErr("short aead body");
  const pad = body[0];
  const payloadLen = body.length - 1 - pad;
  if (pad < 4 || payloadLen < 1) throw netErr("bad padding_length");
  return body.subarray(1, 1 + payloadLen);
}
function nonceOf(cipher) {
  const b = Buffer.from(cipher.iv);
  let carry = cipher.counter;
  for (let i = 11; i >= 4 && carry !== 0n; i--) {
    const v = BigInt(b[i]) + (carry & 0xffn);
    b[i] = Number(v & 0xffn);
    carry = (carry >> 8n) + (v >> 8n);
  }
  return b;
}
function deriveKey(k, h, sessionId, letter, len) {
  const km = mpintBuf(k);
  let acc = sha256(Buffer.concat([km, h, Buffer.from(letter), sessionId]));
  while (acc.length < len)
    acc = Buffer.concat([acc, sha256(Buffer.concat([km, h, acc]))]);
  return acc.subarray(0, len);
}

// ---------- bcrypt_pbkdf (OpenSSH encrypted keys) ----------
// Blowfish P-array/S-boxes are the hex digits of pi; the table was
// generated with a Machin-formula fixed-point computation and
// verified against the known first/last words (243f6a88..3ac372e6).
const BLOWFISH_WORDS = "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89452821e638d01377be5466cf34e90c6cc0ac29b7c97c50dd3f84d5b5b54709179216d5d98979fb1bd1310ba698dfb5ac2ffd72dbd01adfb7b8e1afed6a267e96ba7c9045f12c7f9924a19947b3916cf70801f2e2858efc16636920d871574e69a458fea3f4933d7e0d95748f728eb658718bcd5882154aee7b54a41dc25a59b59c30d5392af26013c5d1b023286085f0ca417918b8db38ef8e79dcb0603a180e6c9e0e8bb01e8a3ed71577c1bd314b2778af2fda55605c60e65525f3aa55ab945748986263e8144055ca396a2aab10b6b4cc5c341141e8cea15486af7c72e993b3ee1411636fbc2a2ba9c55d741831f6ce5c3e169b87931eafd6ba336c24cf5c7a325381289586773b8f48986b4bb9afc4bfe81b6628219361d809ccfb21a991487cac605dec8032ef845d5de98575b1dc262302eb651b8823893e81d396acc50f6d6ff383f442392e0b4482a484200469c8f04a9e1f9b5e21c66842f6e96c9a670c9c61abd388f06a51a0d2d8542f68960fa728ab5133a36eef0b6c137a3be4ba3bf0507efb2a98a1f1651d39af017666ca593e82430e888cee8619456f9fb47d84a5c33b8b5ebee06f75d885c12073401a449f56c16aa64ed3aa62363f77061bfedf72429b023d37d0d724d00a1248db0fead349f1c09b075372c980991b7b25d479d8f6e8def7e3fe501ab6794c3b976ce0bd04c006bac1a94fb6409f60c45e5c9ec2196a246368fb6faf3e6c53b51339b2eb3b52ec6f6dfc511f9b30952ccc814544af5ebd09bee3d004de334afd660f2807192e4bb3c0cba85745c8740fd20b5f39b9d3fbdb5579c0bd1a60320ad6a100c6402c7279679f25fefb1fa3cc8ea5e9f8db3222f83c7516dffd616b152f501ec8ad0552ab323db5fafd23876053317b483e00df829e5c57bbca6f8ca01a87562edf1769dbd542a8f6287effc3ac6732c68c4f5573695b27b0bbca58c8e1ffa35db8f011a010fa3d98fd2183b84afcb56c2dd1d35b9a53e479b6f84565d28e49bc4bfb9790e1ddf2daa4cb7e3362fb1341cee4c6e8ef20cada36774c01d07e9efe2bf11fb495dbda4dae909198eaad8e716b93d5a0d08ed1d0afc725e08e3c5b2f8e7594b78ff6e2fbf2122b648888b812900df01c4fad5ea0688fc31cd1cff191b3a8c1ad2f2f2218be0e1777ea752dfe8b021fa1e5a0cc0fb56f74e818acf3d6ce89e299b4a84fe0fd13e0b77cc43b81d2ada8d9165fa2668095770593cc7314211a1477e6ad206577b5fa86c75442f5fb9d35cfebcdaf0c7b3e89a0d6411bd3ae1e7e4900250e2d2071b35e226800bb57b8e0af2464369bf009b91e5563911d59dfa6aa78c14389d95a537f207d5ba202e5b9c5832603766295cfa911c819684e734a41b3472dca7b14a94a1b5100529a532915d60f573fbc9bc6e42b60a47681e6740008ba6fb5571be91ff296ec6b2a0dd915b6636521e7b9f9b6ff34052ec585566453b02d5da99f8fa108ba47996e85076a4b7a70e9b5b32944db75092ec4192623ad6ea6b049a7df7d9cee60b88fedb266ecaa8c71699a17ff5664526cc2b19ee1193602a575094c29a0591340e4183a3e3f54989a5b429d656b8fe4d699f73fd6a1d29c07efe830f54d2d38e6f0255dc14cdd20868470eb266382e9c6021ecc5e09686b3f3ebaefc93c9718146b6a70a1687f358452a0e286b79c5305aa5007373e07841c7fdeae5c8e7d44ec5716f2b8b03ada37f0500c0df01c1f040200b3ffae0cf51a3cb574b225837a58dc0921bdd19113f97ca92ff69432477322f547013ae5e58137c2dadcc8b576349af3dda7a94461460fd0030eecc8c73ea4751e41e238cd993bea0e2f3280bba1183eb3314e548b384f6db9086f420d03f60a04bf2cb8129024977c795679b072bcaf89afde9a771fd9930810b38bae12dccf3f2e5512721f2e6b7124501adde69f84cd877a5847187408da17bc9f9abce94b7d8cec7aec3adb851dfa63094366c464c3d2ef1c18473215d908dd433b3724c2ba1612a14d432a65c45150940002133ae4dd71dff89e10314e5581ac77d65f11199b043556f1d7a3c76b3c11183b5924a509f28fe6ed97f1fbfa9ebabf2c1e153c6e86e34570eae96fb1860e5e0a5a3e2ab3771fe71c4e3d06fa2965dcb999e71d0f803e89d65266c8252e4cc9789c10b36ac6150eba94e2ea78a5fc3c531e0a2df4f2f74ea7361d2b3d1939260f19c279605223a708f71312b6ebadfe6eeac31f66e3bc4595a67bc883b17f37d1018cff28c332ddefbe6c5aa56558218568ab9802eecea50fdb2f953b2aef7dad5b6e2f841521b62829076170ecdd4775619f151013cca830eb61bd960334fe1eaa0363cfb5735c904c70a239d59e9e0bcbaade14eecc86bc60622ca79cab5cabb2f3846e648b1eaf19bdf0caa02369b9655abb5040685a323c2ab4b3319ee9d5c021b8f79b540b19875fa09995f7997e623d7da8f837889a97e32d7711ed935f166812810e358829c7e61fd696dedfa17858ba9957f584a51b2272639b83c3ff1ac24696cdb30aeb532e30548fd948e46dbc312858ebf2ef34c6ffeafe28ed61ee7c3c735d4a14d9e864b7e342105d14203e13e045eee2b6a3aaabeadb6c4f15facb4fd0c742f442ef6abbb5654f3b1d41cd2105d81e799e86854dc7e44b476a3d816250cf62a1f25b8d2646fc8883a0c1c7b6a37f1524c369cb749247848a0b5692b285095bbf00ad19489d1462b17423820e0058428d2a0c55f5ea1dadf43e233f70613372f0928d937e41d65fecf16c223bdb7cde3759cbee74604085f2a7ce77326ea607808419f8509ee8efd85561d99735a969a7aac50c06c25a04abfc800bcadc9e447a2ec3453484fdd567050e1e9ec9db73dbd3105588cd675fda79e3674340c5c43465713e38d83d28f89ef16dff20153e21e78fb03d4ae6e39f2bdb83adf7e93d5a68948140f7f64c261c94692934411520f77602d4f7bcf46b2ed4a20068d40824713320f46a43b7d4b7500061af1e39f62e9724454614214f74bf8b88404d95fc1d96b591af70f4ddd366a02f45bfbc09ec03bd97857fac6dd031cb850496eb27b355fd3941da2547e6abca0a9a28507825530429f40a2c86dae9b66dfb68dc1462d7486900680ec0a427a18dee4f3ffea2e887ad8cb58ce0067af4d6b6aace1e7cd3375fecce78a399406b2a4220fe9e35d9f385b9ee39d7ab3b124e8b1dc9faf74b6d185626a36631eae397b23a6efa74dd5b43326841e7f7ca7820fbfb0af54ed8feb397454056acba48952755533a3a20838d87fe6ba9b7d096954b55a867bca1159a58cca9296399e1db33a62a4a563f3125f95ef47e1c9029317cfdf8e80204272f7080bb155c05282ce395c11548e4c66d2248c1133fc70f86dc07f9c9ee41041f0f404779a45d886e17325f51ebd59bc0d1f2bcc18f41113564257b7834602a9c60dff8e8a31f636c1b0e12b4c202e1329eaf664fd1cad181156b2395e0333e92e13b240b62eebeb92285b2a20ee6ba0d99de720c8c2da2f728d012784595b794fd647d0862e7ccf5f05449a36f877d48fac39dfd27f33e8d1e0a476341992eff743a6f6eabf4f8fd37a812dc60a1ebddf8991be14cdb6e6b0dc67b55106d672c372765d43bdcd0e804f1290dc7cc00ffa3b5390f92690fed0b667b9ffbcedb7d9ca091cf0bd9155ea3bb132f88515bad247b9479bf763bd6eb37392eb3cc1159798026e297f42e312d6842ada7c66a2b3b12754ccc782ef11c6a124237b79251e706a1bbe64bfb63501a6b101811caedfa3d25bdd8e2e1c3c9444216590a121386d90cec6ed5abea2a64af674eda86a85fbebfe98864e4c3fe9dbc8057f0f7c08660787bf86003604dd1fd8346f6381fb07745ae04d736fccc83426b33f01eab71b08041873c005e5f77a057bebde8ae2455464299bf582e614e58f48ff2ddfda2f474ef388789bdc25366f9c3c8b38e74b475f25546fcd9b97aeb26618b1ddf84846a0e79915f95e2466e598e20b457708cd55591c902de4cb90bace1bb8205d011a862487574a99eb77f19b6e0a9dc09662d09a1c4324633e85a1f0209f0be8c4a99a0251d6efe101ab93d1d0ba5a4dfa186f20f2868f169dcb7da83573906fea1e2ce9b4fcd7f5250115e01a70683faa002b5c40de6d0279af88c27773f8641c3604c0661a806b5f0177a28c0f586e0006058aa30dc7d6211e69ed72338ea6353c2dd94c2c21634bbcbee5690bcb6deebfc7da1ce591d766f05e4094b7c018839720a3d7c927c2486e3725f724d9db91ac15bb4d39eb8fced54557808fca5b5d83d7cd34dad0fc41e50ef5eb161e6f8a28514d96c51133c6fd5c7e756e14ec4362abfceddc6c837d79a323492638212670efa8e406000e03a39ce37d3faf5cfabc277375ac52d1b5cb0679e4fa33742d382274099bc9bbed5118e9dbf0f7315d62d1c7ec700c47bb78c1b6b21a19045b26eb1be6a366eb45748ab2fbc946e79c6a376d26549c2c8530ff8ee468dde7dd5730a1d4cd04dc62939bbdba9ba4650ac9526e8be5ee304a1fad5f06a2d519a63ef8ce29a86ee22c089c2b843242ef6a51e03aa9cf2d0a483c061ba9be96a4d8fe51550ba645bd62826a2f9a73a3ae14ba99586ef5562e9c72fefd3f752f7da3f046f6977fa0a5980e4a91587b086019b09e6ad3b3ee593e990fd5a9e34d7972cf0b7d9022b8b5196d5ac3a017da67dd1cf3ed67c7d2d281f9f25cfadf2b89b5ad6b4725a88f54ce029ac71e019a5e647b0acfded93fa9be8d3c48d283b57ccf8d5662979132e28785f0191ed756055f7960e44e3d35e8c15056dd488f46dba03a161250564f0bdc3eb9e153c9057a297271aeca93a072a1b3f6d9b1e6321f5f59c66fb26dcf3197533d928b155fdf5035634828aba3cbb28517711c20ad9f8abcc5167ccad925f4de817513830dc8e379d58629320f991ea7a90c2fb3e7bce5121ce64774fbe32a8b6e37ec3293d4648de53696413e680a2ae0810dd6db22469852dfd09072166b39a460a6445c0dd586cdecf1c20c8ae5bbef7dd1b588d40ccd2017f6bb4e3bbdda26a7e3a59ff453e350a44bcb4cdd572eacea8fa6484bb8d6612aebf3c6f47d29be463542f5d9eaec2771bf64e6370740e0d8de75b1357f8721671af537d5d4040cb084eb4e2cc34d2466a0115af84e1b0042895983a1d06b89fb4ce6ea0486f3f3b823520ab82011a1d4b277227f8611560b1e7933fdcbb3a792b344525bda08839e151ce794b2f32c9b7a01fbac9e01cc87ebcc7d1f6cf0111c3a1e8aac71a908749d44fbd9ad0dadecbd50ada380339c32ac69136678df9317ce0b12b4ff79e59b743f5bb3af2d519ff27d9459cbf97222c15e6fc2a0f91fc719b941525fae59361ceb69cebc2a8645912baa8d1b6c1075ee3056a0c10d25065cb03a442e0ec6e0e1698db3b4c98a0be3278e9649f1f9532e0d392dfd3a0342b8971f21e1b0a74414ba3348cc5be7120c37632d8df359f8d9b992f2ee60b6f470fe3f11de54cda541edad891ce6279cfcd3e7e6f1618b166fd2c1d05848fd2c5f6fb2299f523f357a632762393a8353156cccd02acf081625a75ebb56e16369788d273ccde96629281b949d04c50901b71c65614e6c6c7bd327a140a45e1d006c3f27b9ac9aa53fd62a80f00bb25bfe235bdd2f671126905b2040222b6cbcf7ccd769c2b53113ec01640e3d338abbd602547adf0ba38209cf746ce7677afa1c52075606085cbfe4e8ae88dd87aaaf9b04cf9aa7e1948c25c02fb8a8c01c36ae4d6ebe1f990d4f869a65cdea03f09252dc208e69fb74e6132ce77e25b578fdfe33ac372e6";
function blowfishInit() {
  const w = new Uint32Array(1042);
  for (let i = 0; i < 1042; i++)
    w[i] = parseInt(BLOWFISH_WORDS.slice(i * 8, i * 8 + 8), 16);
  return w;
}
function blowfishEncipher(st, lr) {
  const P = st.subarray(0, 18), S = st.subarray(18);
  const F = (x) => (((S[x >>> 24] + S[256 + ((x >>> 16) & 0xff)]) >>> 0)
    ^ S[512 + ((x >>> 8) & 0xff)]) + S[768 + (x & 0xff)] >>> 0;
  let l = lr[0] ^ P[0], r = lr[1];
  for (let i = 1; i <= 16; i += 2) {
    r ^= F(l) ^ P[i];
    l ^= F(r) ^ P[i + 1];
  }
  lr[0] = r ^ P[17];
  lr[1] = l;
}
function bcryptHash(st, sha512pass, salt) {
  // EksBlowfish over SHA512(pass)/SHA512(salt): expand with salt,
  // then 64 expand0 rounds (salt then pass), magic ciphertext
  // encrypted 64 times, little-endian word output (bcrypt_pbkdf.c).
  const expandZero = (key) => {
    for (let i = 0; i < 18; i++) {
      let v = 0;
      for (let j = 0; j < 4; j++)
        v = ((v << 8) | key[(i * 4 + j) % key.length]) >>> 0;
      st[i] ^= v;
    }
    const lr = [0, 0];
    for (let i = 0; i < 1042; i += 2) {
      blowfishEncipher(st, lr);
      st[i] = lr[0]; st[i + 1] = lr[1];
    }
  };
  for (let i = 0; i < 18; i++) {
    let v = 0;
    for (let j = 0; j < 4; j++)
      v = ((v << 8) | sha512pass[(i * 4 + j) % sha512pass.length]) >>> 0;
    st[i] ^= v;
  }
  const lr = [0, 0];
  let saltOff = 0;
  const nextSaltWord = () => {
    let v = 0;
    for (let j = 0; j < 4; j++) {
      v = ((v << 8) | salt[saltOff % salt.length]) >>> 0;
      saltOff++;
    }
    return v;
  };
  for (let i = 0; i < 1042; i += 2) {
    lr[0] ^= nextSaltWord();
    lr[1] ^= nextSaltWord();
    blowfishEncipher(st, lr);
    st[i] = lr[0]; st[i + 1] = lr[1];
  }
  for (let round = 0; round < 64; round++) {
    expandZero(salt);
    expandZero(sha512pass);
  }
  const magic = Buffer.from("OxychromaticBlowfishSwatDynamite", "ascii");
  const cdata = new Uint32Array(8);
  for (let i = 0; i < 8; i++) cdata[i] = magic.readUInt32BE(i * 4);
  for (let round = 0; round < 64; round++)
    for (let i = 0; i < 8; i += 2) {
      const pair = [cdata[i], cdata[i + 1]];
      blowfishEncipher(st, pair);
      cdata[i] = pair[0]; cdata[i + 1] = pair[1];
    }
  const out = Buffer.alloc(32);
  for (let i = 0; i < 8; i++) out.writeUInt32LE(cdata[i], i * 4);
  return out;
}
function bcryptPbkdf(pass, salt, rounds, keylen) {
  const sha512 = (b) => crypto.createHash("sha512").update(b).digest();
  const passHash = sha512(Buffer.from(pass, "utf8"));
  const out = Buffer.alloc(keylen);
  const blocks = Math.ceil(keylen / 32);
  for (let block = 1; block <= blocks; block++) {
    let saltHash = sha512(Buffer.concat([salt, u32buf(block)]));
    let acc = null;
    for (let round = 0; round < rounds; round++) {
      const st = blowfishInit();
      const tmp = bcryptHash(st, passHash, saltHash);
      if (acc === null) acc = Buffer.from(tmp);
      else for (let i = 0; i < 32; i++) acc[i] ^= tmp[i];
      saltHash = sha512(tmp);
    }
    // bcrypt_pbkdf output interleave: byte i of block b goes to
    // position i*blocks + (b-1) (OpenBSD bcrypt_pbkdf.c).
    for (let i = 0; i < 32; i++) {
      const pos = i * blocks + (block - 1);
      if (pos < keylen) out[pos] = acc[i];
    }
  }
  return out;
}

// ---------- session / packet layer ----------
function handshakeDeadline() {
  const v = process.env.SA_SSH_HANDSHAKE_MS;
  const ms = v === undefined ? 60000
    : (/^-?\d+$/.test(v.trim()) ? parseInt(v, 10) : 60000);
  return ms <= 0 ? null : Date.now() + ms;
}
class Session {
  constructor(sock, role) {
    this.sock = sock;
    this.role = role;
    this.inbuf = Buffer.alloc(0);
    this.waiters = [];
    this.sockErr = null;
    this.sendCipher = null; // {key, iv, counter}
    this.recvCipher = null;
    this.established = false;
    this.peerVersion = "";
    this.hostKeyBlob = null;
    this.sessionId = null;
    this.nextChannelId = 0;
    this.userauthStarted = false;
    this.closed = false;
    this.junkCount = 0;
    this.baseTimeout = 20000;
    this.deadline = handshakeDeadline();
    sock.setNoDelay(true);
    sock.on("data", (d) => {
      this.inbuf = Buffer.concat([this.inbuf, d]);
      this.wake();
    });
    sock.on("error", (e) => { this.sockErr = e; this.wake(); });
    sock.on("close", () => { if (!this.sockErr) this.sockErr = new Error("eof"); this.wake(); });
    sock.on("end", () => { if (!this.sockErr) this.sockErr = new Error("eof"); this.wake(); });
  }
  wake() { const w = this.waiters.splice(0); for (const f of w) f(); }
  ioStatus() { return this.established ? 6 : 7; }
  armMs() {
    if (this.deadline === null) return this.baseTimeout;
    const remaining = this.deadline - Date.now();
    if (remaining <= 0) throw netErr("ssh handshake deadline exceeded");
    return Math.min(this.baseTimeout, remaining);
  }
  clearDeadline() { this.deadline = null; }
  writeAll(data) {
    this.armMs();
    return new Promise((resolve, reject) => {
      this.sock.write(data, (e) => {
        if (e) reject(new SshError(this.ioStatus(), "write: " + e.message));
        else resolve();
      });
    });
  }
  async readExactly(n) {
    for (;;) {
      if (this.inbuf.length >= n) {
        const out = this.inbuf.subarray(0, n);
        this.inbuf = this.inbuf.subarray(n);
        return out;
      }
      if (this.sockErr)
        throw new SshError(this.ioStatus(), "read: " + this.sockErr.message);
      const ms = this.armMs();
      const timedOut = await new Promise((resolve) => {
        const t = setTimeout(() => resolve(true), ms);
        this.waiters.push(() => { clearTimeout(t); resolve(false); });
      });
      if (timedOut && this.inbuf.length < n && !this.sockErr)
        throw new SshError(this.ioStatus(), "read: timeout");
    }
  }
  async readLine() {
    for (;;) {
      const i = this.inbuf.indexOf(0x0a);
      if (i >= 0) {
        let line = this.inbuf.subarray(0, i).toString("utf8");
        this.inbuf = this.inbuf.subarray(i + 1);
        if (line.endsWith("\r")) line = line.slice(0, -1);
        return line;
      }
      if (this.inbuf.length > 1024) throw netErr("version line too long");
      if (this.sockErr)
        throw new SshError(this.ioStatus(), "read: " + this.sockErr.message);
      const ms = this.armMs();
      const timedOut = await new Promise((resolve) => {
        const t = setTimeout(() => resolve(true), ms);
        this.waiters.push(() => { clearTimeout(t); resolve(false); });
      });
      if (timedOut && this.inbuf.indexOf(0x0a) < 0 && !this.sockErr)
        throw new SshError(this.ioStatus(), "read: timeout");
    }
  }
  async sendPacket(payload) {
    const wire = this.sendCipher ? gcmSeal(this.sendCipher, payload)
                                 : encodePacket(payload, false);
    await this.writeAll(wire);
  }
  async recvPacket() {
    const lenStr = await this.readExactly(4);
    const packetLength = lenStr.readUInt32BE(0);
    if (packetLength < 5 || packetLength > MAX_PACKET)
      throw netErr("bad packet_length");
    if (!this.recvCipher) {
      if ((packetLength + 4) % 8 !== 0) throw netErr("packet not block aligned");
      const body = await this.readExactly(packetLength);
      const pad = body[0];
      if (pad < 4 || pad >= packetLength) throw netErr("bad padding_length");
      const payloadLen = packetLength - 1 - pad;
      if (payloadLen < 1) throw netErr("empty payload");
      return body.subarray(1, 1 + payloadLen);
    }
    if (packetLength % 8 !== 0 && (packetLength + 4) % 8 !== 0)
      throw netErr("packet not block aligned");
    const rest = await this.readExactly(packetLength + 16);
    return gcmOpen(this.recvCipher, lenStr,
                   rest.subarray(0, packetLength),
                   rest.subarray(packetLength, packetLength + 16));
  }
  async recvMsg() {
    for (;;) {
      const payload = await this.recvPacket();
      const code = payload[0];
      if (code === 2 || code === 3 || code === 4 || code === 7) {
        this.junkCount++;
        if (this.junkCount > 1000) throw netErr("junk packet flood");
        continue;
      }
      if (code === 1) {
        let desc = "";
        try {
          const r = new Reader(payload);
          r.u8(); r.u32(); desc = r.string().toString("utf8");
        } catch {}
        throw netErr("peer disconnect" + (desc ? ": " + desc : ""));
      }
      return payload;
    }
  }
  async handleGlobal(payload) {
    if (payload[0] !== 80) return false;
    const r = new Reader(payload);
    r.u8(); r.string();
    const wantReply = r.boolean();
    if (wantReply) await this.sendPacket(build(82, []));
    return true;
  }
  disconnect() {
    if (this.closed) return;
    this.closed = true;
    const p = build(1, [u32buf(11), strBuf("bye"), strBuf("")]);
    try {
      const wire = this.sendCipher ? gcmSeal(this.sendCipher, p)
                                   : encodePacket(p, false);
      this.sock.write(wire, () => this.sock.destroy());
      setTimeout(() => this.sock.destroy(), 250).unref();
    } catch { this.sock.destroy(); }
  }
}
async function exchangeVersions(s) {
  await s.writeAll(Buffer.from(OUR_VERSION + "\r\n", "utf8"));
  let bannerLeft = 50;
  for (;;) {
    const line = await s.readLine();
    if (line.startsWith("SSH-")) {
      if (line.length > 255) throw netErr("version line too long");
      if (line.length < 8) throw netErr("not an SSH version line");
      if (!line.startsWith("SSH-2.0-") && !line.startsWith("SSH-1.99-"))
        throw unsup("SSH protocol version " + line.slice(4, 7));
      s.peerVersion = line;
      return;
    }
    if (bannerLeft <= 0) throw netErr("too many banner lines before SSH version");
    if (line.length > 255) throw netErr("banner line too long");
    bannerLeft--;
  }
}
function ourKexinit() {
  return {
    cookie: crypto.randomBytes(16),
    kex: ["curve25519-sha256", "curve25519-sha256@libssh.org"],
    hostKey: ["ssh-ed25519"],
    encC2s: ["aes256-gcm@openssh.com", "aes128-gcm@openssh.com"],
    encS2c: ["aes256-gcm@openssh.com", "aes128-gcm@openssh.com"],
    macC2s: ["hmac-sha2-256"], macS2c: ["hmac-sha2-256"],
    compC2s: ["none"], compS2c: ["none"],
    langC2s: [], langS2c: [], follows: false,
  };
}
function encodeKexinit(k) {
  return build(20, [k.cookie,
    ...[k.kex, k.hostKey, k.encC2s, k.encS2c, k.macC2s, k.macS2c,
        k.compC2s, k.compS2c, k.langC2s, k.langS2c].map(nameListBuf),
    Buffer.from([k.follows ? 1 : 0]), u32buf(0)]);
}
function decodeKexinit(payload) {
  const r = new Reader(payload);
  if (r.u8() !== 20) throw netErr("not KEXINIT");
  const k = { cookie: r.bytes(16) };
  k.kex = r.nameList(); k.hostKey = r.nameList();
  k.encC2s = r.nameList(); k.encS2c = r.nameList();
  k.macC2s = r.nameList(); k.macS2c = r.nameList();
  k.compC2s = r.nameList(); k.compS2c = r.nameList();
  k.langC2s = r.nameList(); k.langS2c = r.nameList();
  k.follows = r.boolean();
  r.u32();
  r.expectEnd();
  return k;
}
function negotiate(client, server) {
  const a = client.find((x) => server.includes(x));
  if (a === undefined) throw unsup("no mutually acceptable algorithm");
  return a;
}
const edBlob = (pub) => Buffer.concat([strBuf("ssh-ed25519"), strBuf(pub)]);
function parseEdBlob(blob) {
  const r = new Reader(blob);
  const alg = r.string().toString("utf8");
  if (alg !== "ssh-ed25519") throw netErr("host key alg " + alg);
  const pub = r.string();
  r.expectEnd();
  if (pub.length !== 32) throw netErr("bad ed25519 pub length");
  return pub;
}
const sigBlob = (sig) => Buffer.concat([strBuf("ssh-ed25519"), strBuf(sig)]);
function gcmKeyLen(enc) {
  return enc === "aes256-gcm@openssh.com" ? 32
       : enc === "aes128-gcm@openssh.com" ? 16 : null;
}
async function doKex(s, hostSeed) {
  await exchangeVersions(s);
  const vC = s.role === "client" ? OUR_VERSION : s.peerVersion;
  const vS = s.role === "client" ? s.peerVersion : OUR_VERSION;
  const ours = ourKexinit();
  const ourPayload = encodeKexinit(ours);
  await s.sendPacket(ourPayload);
  const peerPayload = await s.recvMsg();
  const peer = decodeKexinit(peerPayload);
  const iC = s.role === "client" ? ourPayload : peerPayload;
  const iS = s.role === "client" ? peerPayload : ourPayload;
  const clientKex = s.role === "client" ? ours : peer;
  const serverKex = s.role === "client" ? peer : ours;
  const neg = {
    kex: negotiate(clientKex.kex, serverKex.kex),
    hostKey: negotiate(clientKex.hostKey, serverKex.hostKey),
    encC2s: negotiate(clientKex.encC2s, serverKex.encC2s),
    encS2c: negotiate(clientKex.encS2c, serverKex.encS2c),
    macC2s: negotiate(clientKex.macC2s, serverKex.macC2s),
    macS2c: negotiate(clientKex.macS2c, serverKex.macS2c),
    compC2s: negotiate(clientKex.compC2s, serverKex.compC2s),
    compS2c: negotiate(clientKex.compS2c, serverKex.compS2c),
  };
  if (neg.kex !== "curve25519-sha256" && neg.kex !== "curve25519-sha256@libssh.org")
    throw unsup("kex " + neg.kex);
  if (neg.hostKey !== "ssh-ed25519") throw unsup("host key " + neg.hostKey);
  if (gcmKeyLen(neg.encC2s) === null || gcmKeyLen(neg.encS2c) === null)
    throw unsup("cipher (only aes256/128-gcm@openssh.com)");
  if (neg.compC2s !== "none" || neg.compS2c !== "none")
    throw unsup("compression");
  if (peer.follows && (peer.kex[0] !== neg.kex || peer.hostKey[0] !== neg.hostKey))
    await s.recvPacket();
  const { privateKey, pub: qOurs } = x25519Keypair();
  let qC, qS, kS;
  if (s.role === "client") {
    await s.sendPacket(build(30, [strBuf(qOurs)]));
    const reply = await s.recvMsg();
    const r = new Reader(reply);
    if (r.u8() !== 31) throw netErr("not KEX_ECDH_REPLY");
    const hostKeyBlob = r.string();
    qS = r.string();
    const signature = r.string();
    r.expectEnd();
    if (qS.length !== 32) throw netErr("bad Q_S length");
    qC = qOurs;
    kS = { hostKeyBlob, signature };
  } else {
    const init = await s.recvMsg();
    const r = new Reader(init);
    if (r.u8() !== 30) throw netErr("not KEX_ECDH_INIT");
    qC = r.string();
    r.expectEnd();
    if (qC.length !== 32) throw netErr("bad Q_C length");
    qS = qOurs;
    const blob = edBlob(edPubFromSeed(hostSeed));
    let k;
    try { k = x25519Shared(privateKey, qC); }
    catch { throw netErr("x25519 shared secret is zero"); }
    if (k.every((b) => b === 0)) throw netErr("x25519 shared secret is zero");
    const h = sha256(Buffer.concat([
      strBuf(vC), strBuf(vS), strBuf(iC), strBuf(iS),
      strBuf(blob), strBuf(qC), strBuf(qS), mpintBuf(k)]));
    const signature = sigBlob(edSign(hostSeed, h));
    await s.sendPacket(build(31, [strBuf(blob), strBuf(qS), strBuf(signature)]));
    kS = { hostKeyBlob: blob, signature };
  }
  const qPeer = s.role === "client" ? qS : qC;
  let k;
  try { k = x25519Shared(privateKey, qPeer); }
  catch { throw netErr("x25519 shared secret is zero/short"); }
  if (k.length !== 32 || k.every((b) => b === 0))
    throw netErr("x25519 shared secret is zero/short");
  const h = sha256(Buffer.concat([
    strBuf(vC), strBuf(vS), strBuf(iC), strBuf(iS),
    strBuf(kS.hostKeyBlob), strBuf(qC), strBuf(qS), mpintBuf(k)]));
  if (s.role === "client") {
    const r0 = new Reader(kS.hostKeyBlob);
    const blobAlg = r0.string().toString("utf8");
    if (blobAlg !== neg.hostKey) throw netErr("host key blob alg != negotiated");
    const pub = parseEdBlob(kS.hostKeyBlob);
    const rs = new Reader(kS.signature);
    const sigAlg = rs.string().toString("utf8");
    const sigBytes = rs.string();
    rs.expectEnd();
    if (sigAlg !== "ssh-ed25519" || sigBytes.length !== 64)
      throw netErr("bad host key signature blob");
    if (!edVerify(pub, h, sigBytes))
      throw netErr("host key signature over H invalid");
    s.hostKeyBlob = kS.hostKeyBlob;
  }
  const keys = {
    ivC2s: deriveKey(k, h, h, "A", 12), ivS2c: deriveKey(k, h, h, "B", 12),
    keyC2s: deriveKey(k, h, h, "C", gcmKeyLen(neg.encC2s)),
    keyS2c: deriveKey(k, h, h, "D", gcmKeyLen(neg.encS2c)),
  };
  const send = s.role === "client"
    ? { key: keys.keyC2s, iv: keys.ivC2s } : { key: keys.keyS2c, iv: keys.ivS2c };
  const recv = s.role === "client"
    ? { key: keys.keyS2c, iv: keys.ivS2c } : { key: keys.keyC2s, iv: keys.ivC2s };
  await s.sendPacket(build(21, []));
  s.sendCipher = { ...send, counter: 0n };
  const nk = await s.recvMsg();
  if (nk[0] !== 21) throw netErr("expected NEWKEYS");
  s.recvCipher = { ...recv, counter: 0n };
  s.sessionId = h;
  s.established = true;
  if (s.role === "client") s.clearDeadline();
}

// ---------- userauth (client) ----------
async function ensureUserauthService(s) {
  if (s.userauthStarted) return;
  s.userauthStarted = true;
  await s.sendPacket(build(5, [strBuf("ssh-userauth")]));
  for (;;) {
    const payload = await s.recvMsg();
    if (payload[0] === 6) return;
    if (payload[0] === 53) continue;
    throw netErr("expected service accept");
  }
}
async function clientAuthPassword(s, user, password) {
  await ensureUserauthService(s);
  await s.sendPacket(build(50, [strBuf(user), strBuf("ssh-connection"),
    strBuf("password"), Buffer.from([0]), strBuf(password)]));
  for (;;) {
    const payload = await s.recvMsg();
    if (payload[0] === 52) return;
    if (payload[0] === 53) continue;
    if (payload[0] === 51 || payload[0] === 60)
      throw new SshError(4, "access denied");
    throw netErr("unexpected auth msg " + payload[0]);
  }
}
function publickeyAuthData(s, user, blob) {
  if (!s.sessionId) throw netErr("publickey auth before kex");
  return Buffer.concat([strBuf(s.sessionId), Buffer.from([50]),
    strBuf(user), strBuf("ssh-connection"), strBuf("publickey"),
    Buffer.from([1]), strBuf("ssh-ed25519"), strBuf(blob)]);
}
async function clientAuthPublickey(s, user, seed) {
  const blob = edBlob(edPubFromSeed(seed));
  await ensureUserauthService(s);
  await s.sendPacket(build(50, [strBuf(user), strBuf("ssh-connection"),
    strBuf("publickey"), Buffer.from([0]), strBuf("ssh-ed25519"),
    strBuf(blob)]));
  let accepted = false;
  for (;;) {
    const payload = await s.recvMsg();
    if (payload[0] === 60) break;
    if (payload[0] === 52) { accepted = true; break; }
    if (payload[0] === 53) continue;
    if (payload[0] === 51) throw new SshError(4, "access denied");
    throw netErr("unexpected auth msg " + payload[0]);
  }
  if (accepted) return;
  const data = publickeyAuthData(s, user, blob);
  await s.sendPacket(build(50, [strBuf(user), strBuf("ssh-connection"),
    strBuf("publickey"), Buffer.from([1]), strBuf("ssh-ed25519"),
    strBuf(blob), strBuf(sigBlob(edSign(seed, data)))]));
  for (;;) {
    const payload = await s.recvMsg();
    if (payload[0] === 52) return;
    if (payload[0] === 53) continue;
    if (payload[0] === 51 || payload[0] === 60)
      throw new SshError(4, "access denied");
    throw netErr("unexpected auth msg " + payload[0]);
  }
}

// ---------- channel helpers ----------
function windowCredit(ch, add) {
  ch.peerWindow = Math.min(0xffffffff, ch.peerWindow + add);
}
function windowDeduct(ch, len) {
  if (len > ch.inRemaining) throw netErr("channel window exceeded");
  ch.inRemaining -= len;
}
async function sendWindowAdjust(s, peerId, add) {
  await s.sendPacket(build(93, [u32buf(peerId), u32buf(add)]));
}
async function refuseChannelOpen(s, payload, reason, desc) {
  const r = new Reader(payload);
  r.u8(); r.string();
  const sender = r.u32();
  await s.sendPacket(build(92, [u32buf(sender), u32buf(reason),
    strBuf(desc), strBuf("")]));
}
async function clientExec(s, command) {
  const localId = s.nextChannelId++;
  await s.sendPacket(build(90, [strBuf("session"), u32buf(localId),
    u32buf(OUR_WINDOW), u32buf(OUR_MAX_PACKET)]));
  let peerId;
  for (;;) {
    const payload = await s.recvMsg();
    if (payload[0] === 91) {
      const r = new Reader(payload);
      r.u8();
      const recipient = r.u32();
      peerId = r.u32(); r.u32(); r.u32();
      if (recipient !== localId) throw netErr("channel id mismatch");
      break;
    }
    if (payload[0] === 92) throw ioErr("channel open refused");
    if (await s.handleGlobal(payload)) continue;
    throw netErr("unexpected msg during channel open");
  }
  await s.sendPacket(build(98, [u32buf(peerId), strBuf("exec"),
    Buffer.from([1]), strBuf(command)]));
  const outParts = [], errParts = [];
  let outLen = 0, errLen = 0, exitStatus = -1, accepted = false;
  let unadjusted = 0;
  const ch = { inRemaining: OUR_WINDOW };
  const appendCapped = async (parts, data, isErr) => {
    windowDeduct(ch, data.length);
    if (outLen + errLen + data.length > EXEC_CAP)
      throw ioErr("exec output exceeds 64MiB cap");
    parts.push(data);
    if (isErr) errLen += data.length; else outLen += data.length;
    unadjusted += data.length;
    if (unadjusted >= 512 * 1024) {
      const add = unadjusted;
      unadjusted = 0;
      ch.inRemaining += add;
      await sendWindowAdjust(s, peerId, add);
    }
  };
  for (;;) {
    const payload = await s.recvMsg();
    const code = payload[0];
    if (code === 99) { accepted = true; continue; }
    if (code === 100) {
      if (accepted) continue;
      throw ioErr("exec request refused");
    }
    if (code === 94) {
      const r = new Reader(payload);
      r.u8(); r.u32();
      await appendCapped(outParts, r.string(), false);
      continue;
    }
    if (code === 95) {
      const r = new Reader(payload);
      r.u8(); r.u32();
      const type = r.u32();
      const data = r.string();
      if (type === 1) await appendCapped(errParts, data, true);
      else windowDeduct(ch, data.length);
      continue;
    }
    if (code === 93 || code === 96) continue;
    if (code === 97) {
      await s.sendPacket(build(97, [u32buf(peerId)]));
      if (!accepted) throw ioErr("channel closed pre-exec");
      return { stdout: Buffer.concat(outParts),
               stderr: Buffer.concat(errParts), exitStatus };
    }
    if (code === 98) {
      const r = new Reader(payload);
      r.u8(); r.u32();
      const req = r.string().toString("utf8");
      const wantReply = r.boolean();
      if (req === "exit-status") exitStatus = r.u32();
      else if (req === "exit-signal") { /* exit stays -1 */ }
      else if (wantReply)
        await s.sendPacket(build(100, [u32buf(peerId)]));
      continue;
    }
    if (code === 90) {
      await refuseChannelOpen(s, payload, 2, "unsupported channel type");
      continue;
    }
    if (await s.handleGlobal(payload)) continue;
    throw netErr("unexpected msg during exec");
  }
}

// ---------- generic channel ----------
class Channel {
  constructor(s, localId, peerId, peerWindow, peerMax) {
    this.s = s; this.localId = localId; this.peerId = peerId;
    this.peerWindow = peerWindow; this.peerMax = peerMax;
    this.inbuf = Buffer.alloc(0);
    this.eof = false; this.closed = false;
    this.unadjusted = 0; this.inRemaining = OUR_WINDOW;
  }
  inbound(data) {
    windowDeduct(this, data.length);
    this.inbuf = Buffer.concat([this.inbuf, data]);
  }
  async pump() { // returns true if closed
    const s = this.s;
    const payload = await s.recvMsg();
    const code = payload[0];
    if (code === 93) {
      const r = new Reader(payload);
      r.u8(); r.u32();
      windowCredit(this, r.u32());
      return false;
    }
    if (code === 94 || code === 95) {
      const r = new Reader(payload);
      r.u8(); r.u32();
      if (code === 95) r.u32();
      this.inbound(r.string());
      return false;
    }
    if (code === 96) { this.eof = true; return false; }
    if (code === 97) { this.closed = true; return true; }
    if (code === 98) {
      const r = new Reader(payload);
      r.u8(); r.u32(); r.string();
      const wantReply = r.boolean();
      if (wantReply) await s.sendPacket(build(100, [u32buf(this.peerId)]));
      return false;
    }
    if (code === 90) {
      await refuseChannelOpen(s, payload, 3, "only one session channel");
      return false;
    }
    if (await s.handleGlobal(payload)) return false;
    throw netErr("unexpected msg on channel");
  }
  async writeData(data, stream) {
    const extended = stream === 1;
    const overhead = extended ? 13 : 9;
    const chunkCap = Math.min(this.peerMax, OUR_MAX_PACKET) - overhead;
    if (chunkCap <= 0) throw netErr("peer max packet too small");
    let off = 0;
    while (off < data.length) {
      if (this.peerWindow <= 0) {
        if (await this.pump()) throw ioErr("channel closed by peer mid-write");
        continue;
      }
      const n = Math.min(data.length - off, chunkCap, this.peerWindow);
      const chunk = data.subarray(off, off + n);
      await this.s.sendPacket(extended
        ? build(95, [u32buf(this.peerId), u32buf(1), strBuf(chunk)])
        : build(94, [u32buf(this.peerId), strBuf(chunk)]));
      this.peerWindow -= n;
      off += n;
    }
    return data.length;
  }
  async maybeAdjust() {
    if (this.unadjusted >= 512 * 1024) {
      const add = this.unadjusted;
      this.unadjusted = 0;
      this.inRemaining += add;
      await sendWindowAdjust(this.s, this.peerId, add);
    }
  }
  async readExactly(n) {
    for (;;) {
      if (this.inbuf.length >= n) {
        const out = this.inbuf.subarray(0, n);
        this.inbuf = this.inbuf.subarray(n);
        this.unadjusted += n;
        await this.maybeAdjust();
        return out;
      }
      if (this.eof || this.closed) throw ioErr("channel eof");
      await this.pump();
    }
  }
  async readSome(cap) {
    if (cap <= 0) return Buffer.alloc(0);
    for (;;) {
      if (this.inbuf.length > 0) {
        const n = Math.min(cap, this.inbuf.length);
        const out = this.inbuf.subarray(0, n);
        this.inbuf = this.inbuf.subarray(n);
        this.unadjusted += n;
        await this.maybeAdjust();
        return out;
      }
      if (this.eof || this.closed) return Buffer.alloc(0);
      await this.pump();
    }
  }
  async request(request, extraParts) {
    await this.s.sendPacket(build(98, [u32buf(this.peerId),
      strBuf(request), Buffer.from([1]), ...extraParts]));
    for (;;) {
      const payload = await this.s.recvMsg();
      const code = payload[0];
      if (code === 99) return;
      if (code === 100) throw ioErr("channel request refused: " + request);
      if (code === 94 || code === 95) {
        const r = new Reader(payload);
        r.u8(); r.u32();
        if (code === 95) r.u32();
        this.inbound(r.string());
        continue;
      }
      if (code === 93) {
        const r = new Reader(payload);
        r.u8(); r.u32();
        windowCredit(this, r.u32());
        continue;
      }
      if (code === 96) { this.eof = true; continue; }
      if (code === 97) throw ioErr("channel closed during request");
      if (await this.s.handleGlobal(payload)) continue;
      throw netErr("unexpected msg during channel request");
    }
  }
  async serverRequest() {
    for (;;) {
      const payload = await this.s.recvMsg();
      const code = payload[0];
      if (code === 98) {
        const r = new Reader(payload);
        r.u8(); r.u32();
        const req = r.string().toString("utf8");
        const wantReply = r.boolean();
        return { req, reader: r, wantReply };
      }
      if (code === 94 || code === 95) {
        const r = new Reader(payload);
        r.u8(); r.u32();
        if (code === 95) r.u32();
        this.inbound(r.string());
        continue;
      }
      if (code === 93) {
        const r = new Reader(payload);
        r.u8(); r.u32();
        windowCredit(this, r.u32());
        continue;
      }
      if (code === 96) { this.eof = true; continue; }
      if (code === 97) throw ioErr("channel closed before request");
      if (await this.s.handleGlobal(payload)) continue;
      throw netErr("expected channel request");
    }
  }
  async reply(success) {
    await this.s.sendPacket(build(success ? 99 : 100, [u32buf(this.peerId)]));
  }
  async close() {
    if (this.closed) return;
    this.closed = true;
    try { await this.s.sendPacket(build(96, [u32buf(this.peerId)])); } catch {}
    try { await this.s.sendPacket(build(97, [u32buf(this.peerId)])); } catch {}
  }
}
async function clientOpenChannel(s) {
  const localId = s.nextChannelId++;
  await s.sendPacket(build(90, [strBuf("session"), u32buf(localId),
    u32buf(OUR_WINDOW), u32buf(OUR_MAX_PACKET)]));
  for (;;) {
    const payload = await s.recvMsg();
    if (payload[0] === 91) {
      const r = new Reader(payload);
      r.u8();
      const recipient = r.u32();
      const sender = r.u32();
      const window = r.u32();
      const maxPacket = r.u32();
      if (recipient !== localId) throw netErr("channel id mismatch");
      return new Channel(s, localId, sender, window, maxPacket);
    }
    if (payload[0] === 92) throw ioErr("channel open refused");
    if (await s.handleGlobal(payload)) continue;
    throw netErr("unexpected msg during channel open");
  }
}
async function serverAcceptChannel(s) {
  const localId = s.nextChannelId++;
  for (;;) {
    const payload = await s.recvMsg();
    if (payload[0] === 90) {
      const r = new Reader(payload);
      r.u8();
      const chanType = r.string().toString("utf8");
      const sender = r.u32();
      const window = r.u32();
      const maxPacket = r.u32();
      if (chanType !== "session") {
        await s.sendPacket(build(92, [u32buf(sender), u32buf(3),
          strBuf("only session channels"), strBuf("")]));
        continue;
      }
      await s.sendPacket(build(91, [u32buf(sender), u32buf(localId),
        u32buf(OUR_WINDOW), u32buf(OUR_MAX_PACKET)]));
      return new Channel(s, localId, sender, window, maxPacket);
    }
    if (await s.handleGlobal(payload)) continue;
    throw netErr("expected channel open");
  }
}

// ---------- SFTP v3 client ----------
class Sftp {
  constructor(channel) { this.ch = channel; this.nextId = 1; }
  async send(payload) {
    await this.ch.writeData(Buffer.concat([u32buf(payload.length), payload]), 0);
  }
  async recv() {
    const lenStr = await this.ch.readExactly(4);
    const len = lenStr.readUInt32BE(0);
    if (len < 1 || len > 1024 * 1024) throw ioErr("sftp packet length");
    return this.ch.readExactly(len);
  }
  async call(typ, parts) {
    const id = this.nextId++;
    await this.send(build(typ, [u32buf(id), ...parts]));
    const resp = await this.recv();
    const r = new Reader(resp);
    const rtyp = r.u8();
    const rid = r.u32();
    if (rid !== id) throw ioErr("sftp response id mismatch");
    return { typ: rtyp, reader: r };
  }
  static statusCode(r) {
    try { return r.u32(); } catch { return -1; }
  }
  async openFile(path, flags) {
    const { typ, reader } = await this.call(3,
      [strBuf(path), u32buf(flags), u32buf(0)]);
    if (typ === 102) return reader.string();
    if (typ === 101)
      throw ioErr("sftp open status " + Sftp.statusCode(reader));
    throw ioErr("sftp open response");
  }
  async closeHandle(handle) {
    try { await this.call(4, [strBuf(handle)]); } catch {}
  }
}
async function sftpOpenSession(s) {
  const ch = await clientOpenChannel(s);
  await ch.request("subsystem", [strBuf("sftp")]);
  const sf = new Sftp(ch);
  await sf.send(build(1, [u32buf(3)]));
  const resp = await sf.recv();
  const r = new Reader(resp);
  if (r.u8() !== 2) throw ioErr("sftp version response");
  r.u32();
  return sf;
}
const u64Parts = (n) => [u32buf(Math.floor(n / 4294967296)), u32buf(n >>> 0)];
async function sftpReadFile(sf, path) {
  const handle = await sf.openFile(path, 1);
  const parts = [];
  let total = 0, offset = 0, result, failure = null;
  try {
    for (;;) {
      const { typ, reader } = await sf.call(5,
        [strBuf(handle), ...u64Parts(offset), u32buf(32768)]);
      if (typ === 103) {
        const data = reader.string();
        if (total + data.length > EXEC_CAP)
          throw ioErr("sftp read exceeds 64MiB cap");
        parts.push(data);
        total += data.length;
        if (data.length === 0) break;
        offset += data.length;
        continue;
      }
      if (typ === 101) {
        const code = Sftp.statusCode(reader);
        if (code === 1) break;
        throw ioErr("sftp read status " + code);
      }
      throw ioErr("sftp read response");
    }
    result = Buffer.concat(parts);
  } catch (e) { failure = e; }
  await sf.closeHandle(handle);
  if (failure) throw failure;
  return result;
}
async function sftpWriteFile(sf, path, data) {
  const handle = await sf.openFile(path, 0x2 | 0x8 | 0x10);
  let failure = null;
  try {
    let offset = 0;
    while (offset < data.length) {
      const n = Math.min(32768, data.length - offset);
      const { typ, reader } = await sf.call(6,
        [strBuf(handle), ...u64Parts(offset),
         strBuf(data.subarray(offset, offset + n))]);
      if (typ === 101 && Sftp.statusCode(reader) === 0) { offset += n; continue; }
      if (typ === 101) throw ioErr("sftp write status");
      throw ioErr("sftp write response");
    }
  } catch (e) { failure = e; }
  await sf.closeHandle(handle);
  if (failure) throw failure;
}
async function sftpStat(sf, path) {
  // STAT is 17 on the wire (REALPATH is 16, ATTRS 105); interp
  // sends 16 and expects 104, which only works against servers
  // that answer its realpath-shaped request with NAME. Send the
  // correct opcode, accept both reply codes (disclosed).
  const { typ, reader } = await sf.call(17, [strBuf(path)]);
  if (typ === 101) throw new SshError(3, "sftp stat miss");
  // ATTRS is 105 on the wire; interp expects 104 (its defect),
  // accept both so real sftp-servers work too (disclosed)
  if (typ !== 104 && typ !== 105) throw ioErr("sftp stat response");
  const flags = reader.u32();
  let size = 0n, perm = 0;
  if (flags & 1) {
    const hi = reader.u32(), lo = reader.u32();
    size = (BigInt(hi) << 32n) | BigInt(lo);
  }
  if (flags & 2) { reader.u32(); reader.u32(); }
  if (flags & 4) perm = reader.u32();
  return { size, isDir: (perm & 0o170000) === 0o040000 };
}

// ---------- key file parsing ----------
function pemBody(text) {
  const lines = text.split("\n");
  let i = 0;
  while (i < lines.length) {
    const line = lines[i].trim();
    i++;
    if (line.startsWith("-----BEGIN")) {
      const acc = [];
      while (i < lines.length) {
        const l = lines[i].trim();
        i++;
        if (l.length >= 5 && l.startsWith("-----") && l.length > 10
            && l.slice(5, 8) === "END")
          return acc.join("");
        acc.push(l);
      }
      return null;
    }
  }
  return null;
}
function base64DecodeStrict(s) {
  const clean = s.split("\n").map((l) => l.trim()).filter(Boolean).join("");
  if (clean.length % 4 !== 0) return null;
  if (!/^[A-Za-z0-9+/]*={0,2}$/.test(clean)) return null;
  // interp val_of rejects '=' outside the final group padding
  const firstPad = clean.indexOf("=");
  if (firstPad >= 0 && firstPad < clean.length - 2) return null;
  return Buffer.from(clean, "base64");
}
function parseOpensshSeed(der, passphrase) {
  const magic = Buffer.from("openssh-key-v1\0", "utf8");
  if (der.length < magic.length || !der.subarray(0, magic.length).equals(magic))
    throw invalid("not an openssh private key");
  const r = new Reader(der);
  r.bytes(magic.length);
  const cipher = r.string().toString("utf8");
  const kdf = r.string().toString("utf8");
  const kdfopts = r.string();
  const nkeys = r.u32();
  if (nkeys !== 1) throw invalid("openssh key count");
  r.string();
  const privEnc = r.string();
  let privBlock;
  if (cipher === "none" && kdf === "none") {
    privBlock = privEnc;
  } else if (cipher === "aes256-ctr" && kdf === "bcrypt") {
    if (!passphrase) throw new SshError(4, "access denied");
    const kr = new Reader(kdfopts);
    const salt = kr.string();
    const rounds = kr.u32();
    if (rounds < 1 || rounds > 1000) throw invalid("bcrypt rounds");
    if (privEnc.length % 16 !== 0) throw invalid("encrypted block length");
    const material = bcryptPbkdf(passphrase, salt, rounds, 48);
    const d = crypto.createDecipheriv("aes-256-ctr",
      material.subarray(0, 32), material.subarray(32, 48));
    privBlock = Buffer.concat([d.update(privEnc), d.final()]);
  } else {
    throw unsup("openssh cipher/kdf " + cipher + "/" + kdf);
  }
  const pr = new Reader(privBlock);
  const check1 = pr.u32(), check2 = pr.u32();
  if (check1 !== check2) throw new SshError(4, "access denied");
  const keytype = pr.string().toString("utf8");
  if (keytype !== "ssh-ed25519") throw unsup("key type " + keytype);
  pr.string();
  const priv = pr.string();
  if (priv.length !== 64) throw invalid("ed25519 private length");
  return priv.subarray(0, 32);
}
function parsePkcs8Seed(der) {
  let pos = 0;
  const byte = () => {
    if (pos >= der.length) throw invalid("pkcs8 der");
    return der[pos++];
  };
  const length = () => {
    const n = byte();
    if (n < 0x80) return n;
    const k = n & 0x7f;
    if (k === 0 || k > 2) throw invalid("pkcs8 der");
    let acc = 0;
    for (let i = 0; i < k; i++) acc = (acc << 8) | byte();
    return acc;
  };
  const tlv = (want, buf, state) => {
    if (state.pos >= buf.length || buf[state.pos++] !== want)
      throw invalid("pkcs8 der");
    let len = buf[state.pos++];
    if (len === undefined) throw invalid("pkcs8 der");
    if (len >= 0x80) {
      const k = len & 0x7f;
      if (k === 0 || k > 2) throw invalid("pkcs8 der");
      len = 0;
      for (let i = 0; i < k; i++) {
        if (state.pos >= buf.length) throw invalid("pkcs8 der");
        len = (len << 8) | buf[state.pos++];
      }
    }
    if (state.pos + len > buf.length) throw invalid("pkcs8 der");
    const body = buf.subarray(state.pos, state.pos + len);
    state.pos += len;
    return body;
  };
  const outer = tlv(0x30, der, { pos: 0 });
  const st = { pos: 0 };
  tlv(0x02, outer, st);
  const alg = tlv(0x30, outer, st);
  if (!alg.equals(Buffer.from([0x06, 0x03, 0x2a, 0x65, 0x70])))
    throw unsup("pkcs8 algorithm");
  const inner = tlv(0x04, outer, st);
  if (inner.length !== 34 || inner[0] !== 0x04 || inner[1] !== 0x20)
    throw invalid("pkcs8 ed25519 inner");
  return inner.subarray(2, 34);
}
function parseEd25519KeyText(text, passphrase) {
  const b64 = pemBody(text);
  if (b64 === null) throw invalid("no pem block");
  const der = base64DecodeStrict(b64);
  if (der === null) throw invalid("pem base64");
  if (der.length >= 15 && der.subarray(0, 14).toString("utf8") === "openssh-key-v1")
    return parseOpensshSeed(der, passphrase || "");
  return parsePkcs8Seed(der);
}
function readKeyFileSeed(path, passphrase) {
  let text;
  try {
    const st = fs.statSync(path);
    if (st.size > 1024 * 1024) return null;
    text = fs.readFileSync(path, "utf8");
  } catch { return null; }
  try { return parseEd25519KeyText(text, passphrase); }
  catch { return null; }
}

// ---------- server pending-message state machine ----------
class ServerSession {
  constructor(sess) {
    this.sess = sess;
    this.serviceStarted = false;
    this.pending = null;
    this.authed = false;
    this.channel = null;
    this.authAttempts = 0;
    this.globalCount = 0;
  }
  async authFailure() {
    await this.sess.sendPacket(build(51,
      [nameListBuf(["password", "publickey"]), Buffer.from([0])]));
  }
  async authNext() {
    if (this.pending) throw invalid("auth message already pending");
    if (this.authed) throw ioErr("already authenticated");
    const s = this.sess;
    while (!this.serviceStarted) {
      const payload = await s.recvMsg();
      if (payload[0] === 5) {
        const r = new Reader(payload);
        r.u8();
        const service = r.string().toString("utf8");
        if (service !== "ssh-userauth")
          throw netErr("unknown service " + service);
        this.serviceStarted = true;
        await s.sendPacket(build(6, [strBuf("ssh-userauth")]));
      } else if (await s.handleGlobal(payload)) {
        if (++this.globalCount > 100) throw netErr("global request flood");
      } else {
        throw netErr("expected service request");
      }
    }
    for (;;) {
      const payload = await s.recvMsg();
      if (payload[0] !== 50) {
        if (await s.handleGlobal(payload)) {
          if (++this.globalCount > 100) throw netErr("global request flood");
          continue;
        }
        throw ioErr("expected userauth request");
      }
      if (++this.authAttempts > 20)
        throw new SshError(4, "too many auth attempts");
      const r = new Reader(payload);
      r.u8();
      const user = r.string().toString("utf8");
      r.string();
      const method = r.string().toString("utf8");
      if (method === "password") {
        const change = r.boolean();
        if (change) { await this.authFailure(); continue; }
        const password = r.string().toString("utf8");
        this.pending = { kind: 1, user, secret: password, state: 0,
                         alg: "", blob: null };
        return this.pending;
      }
      if (method === "publickey") {
        const hasSig = r.boolean();
        const alg = r.string().toString("utf8");
        const blob = r.string();
        if (alg !== "ssh-ed25519") { await this.authFailure(); continue; }
        if (!hasSig) {
          this.pending = { kind: 2, user,
            secret: blob.toString("base64"), state: 0, alg, blob };
          return this.pending;
        }
        const sig = r.string();
        let verified = false;
        try {
          const pub = parseEdBlob(blob);
          const rs = new Reader(sig);
          const sigAlg = rs.string().toString("utf8");
          const sigBytes = rs.string();
          rs.expectEnd();
          verified = sigAlg === "ssh-ed25519" && sigBytes.length === 64
            && edVerify(pub, publickeyAuthData(s, user, blob), sigBytes);
        } catch { verified = false; }
        if (!verified) { await this.authFailure(); continue; }
        this.pending = { kind: 2, user,
          secret: blob.toString("base64"), state: 1, alg, blob };
        return this.pending;
      }
      await this.authFailure();
    }
  }
  async authAccept() {
    if (!this.pending) throw invalid("no pending auth message");
    const pa = this.pending;
    this.pending = null;
    if (pa.kind === 2 && pa.state === 0) {
      await this.sess.sendPacket(build(60, [strBuf(pa.alg), strBuf(pa.blob)]));
    } else {
      await this.sess.sendPacket(build(52, []));
      this.authed = true;
      this.sess.clearDeadline();
    }
  }
  async authDeny() {
    if (!this.pending) throw invalid("no pending auth message");
    this.pending = null;
    await this.authFailure();
  }
  async channelAccept() {
    if (!this.authed) throw ioErr("not authenticated");
    this.channel = await serverAcceptChannel(this.sess);
    return this.channel;
  }
  async channelExec() {
    if (!this.channel) throw invalid("no accepted channel");
    let pumped = 0;
    for (;;) {
      const { req, reader, wantReply } = await this.channel.serverRequest();
      if (req === "exec") {
        const command = reader.string();
        if (wantReply) await this.channel.reply(true);
        return { kind: 1, command };
      }
      if (req === "shell") {
        if (wantReply) await this.channel.reply(true);
        return { kind: 2, command: Buffer.alloc(0) };
      }
      if (wantReply) await this.channel.reply(true);
      if (++pumped > 100) throw netErr("channel request flood");
    }
  }
}

// ---------- ops dispatch (bridge rpc) ----------
let nextId = 1;
const clients = new Map();       // id -> {sess, sftp}
const binds = new Map();         // id -> {srv, seed, queue, waiters, err}
const serverSessions = new Map(); // id -> ServerSession
const channels = new Map();      // id -> Channel
const pulls = new Map();         // id -> Buffer (exec/sftp results)
const b64 = (buf) => buf.toString("base64");
const unb64 = (s) => Buffer.from(s || "", "base64");
function connectTcp(host, port) {
  return new Promise((resolve, reject) => {
    const sock = net.connect({ host, port });
    sock.once("connect", () => resolve(sock));
    sock.once("error", (e) => reject(netErr("cannot connect: " + e.message)));
  });
}
async function handle(req) {
  try {
    switch (req.op) {
      case "ssh_connect": {
        const sock = await connectTcp(req.host, req.port);
        const sess = new Session(sock, "client");
        try { await doKex(sess, null); }
        catch (e) { sock.destroy(); throw e; }
        const id = nextId++;
        clients.set(id, { sess, sftp: null });
        return { status: 0, id };
      }
      case "ssh_fingerprint": {
        const c = clients.get(req.id);
        if (!c || !c.sess.hostKeyBlob) return { status: 6 };
        return { status: 0,
          fp: sha256(c.sess.hostKeyBlob).toString("base64") };
      }
      case "ssh_auth_password": {
        const c = clients.get(req.id);
        try {
          await clientAuthPassword(c.sess,
            unb64(req.user).toString("utf8"),
            unb64(req.password).toString("utf8"));
          return { status: 0 };
        } catch { return { status: 4 }; }
      }
      case "ssh_auth_keyfile": {
        const c = clients.get(req.id);
        const seed = readKeyFileSeed(req.privPath, req.passphrase || "");
        if (!seed) return { status: 4 };
        try {
          await clientAuthPublickey(c.sess,
            unb64(req.user).toString("utf8"), seed);
          return { status: 0 };
        } catch { return { status: 4 }; }
      }
      case "ssh_exec": {
        const c = clients.get(req.id);
        try {
          const r = await clientExec(c.sess, unb64(req.command));
          const outId = nextId++, errId = nextId++;
          pulls.set(outId, r.stdout);
          pulls.set(errId, r.stderr);
          return { status: 0, outPull: outId, errPull: errId,
                   exit: r.exitStatus };
        } catch { return { status: 6 }; }
      }
      case "ssh_pull": {
        const buf = pulls.get(req.id);
        if (!buf) return { status: 6, data: "" };
        const chunk = buf.subarray(req.offset, req.offset + 1048576);
        return { status: 0, data: b64(chunk), total: buf.length };
      }
      case "ssh_pull_free": {
        pulls.delete(req.id);
        return { status: 0 };
      }
      case "ssh_sftp_read": {
        const c = clients.get(req.id);
        try {
          if (!c.sftp) c.sftp = await sftpOpenSession(c.sess);
          const data = await sftpReadFile(c.sftp,
            unb64(req.path).toString("utf8"));
          const pullId = nextId++;
          pulls.set(pullId, data);
          return { status: 0, pull: pullId };
        } catch { return { status: 6 }; }
      }
      case "ssh_sftp_write_begin": {
        const c = clients.get(req.id);
        try {
          if (!c.sftp) c.sftp = await sftpOpenSession(c.sess);
          const handle = await c.sftp.openFile(
            unb64(req.path).toString("utf8"), 0x2 | 0x8 | 0x10);
          const id = nextId++;
          pulls.set(id, { sf: c.sftp, handle, offset: 0 });
          return { status: 0, id };
        } catch { return { status: 6 }; }
      }
      case "ssh_sftp_write_chunk": {
        const w = pulls.get(req.id);
        try {
          const data = unb64(req.data);
          let off = 0;
          while (off < data.length) {
            const n = Math.min(32768, data.length - off);
            const { typ, reader } = await w.sf.call(6,
              [strBuf(w.handle), ...u64Parts(w.offset),
               strBuf(data.subarray(off, off + n))]);
            if (typ === 101 && Sftp.statusCode(reader) === 0) {
              off += n; w.offset += n; continue;
            }
            throw ioErr("sftp write status");
          }
          return { status: 0 };
        } catch { return { status: 6 }; }
      }
      case "ssh_sftp_write_end": {
        const w = pulls.get(req.id);
        pulls.delete(req.id);
        if (w) await w.sf.closeHandle(w.handle);
        return { status: 0 };
      }
      case "ssh_sftp_stat": {
        const c = clients.get(req.id);
        try {
          if (!c.sftp) c.sftp = await sftpOpenSession(c.sess);
        } catch { return { status: 3 }; }
        try {
          const r = await sftpStat(c.sftp, unb64(req.path).toString("utf8"));
          return { status: 0, size: r.size.toString(), isDir: r.isDir };
        } catch { return { status: 3 }; }
      }
      case "ssh_close": {
        const c = clients.get(req.id);
        clients.delete(req.id);
        if (c) c.sess.disconnect();
        return { status: 0 };
      }
      case "ssh_listen": {
        const seed = readKeyFileSeed(req.hostkeyPath, "");
        if (!seed) return { status: 6 };
        if (req.addr !== "" && net.isIP(req.addr) !== 4)
          return { status: 6 };
        const srv = net.createServer();
        const bind = { srv, seed, queue: [], waiters: [], err: null };
        srv.on("connection", (sock) => {
          bind.queue.push(sock);
          const w = bind.waiters.splice(0);
          for (const f of w) f();
        });
        srv.on("error", (e) => {
          bind.err = e;
          const w = bind.waiters.splice(0);
          for (const f of w) f();
        });
        try {
          await new Promise((resolve, reject) => {
            srv.once("error", reject);
            srv.listen(req.port, req.addr === "" ? "0.0.0.0" : req.addr,
                       resolve);
          });
        } catch { return { status: 6 }; }
        const id = nextId++;
        binds.set(id, bind);
        return { status: 0, id, port: srv.address().port };
      }
      case "ssh_bind_close": {
        const b = binds.get(req.id);
        binds.delete(req.id);
        if (b) b.srv.close();
        return { status: 0 };
      }
      case "ssh_accept": {
        const b = binds.get(req.id);
        try {
          while (b.queue.length === 0) {
            if (b.err) throw netErr("accept: " + b.err.message);
            await new Promise((resolve) => b.waiters.push(resolve));
          }
          const sock = b.queue.shift();
          const sess = new Session(sock, "server");
          try { await doKex(sess, b.seed); }
          catch (e) { sock.destroy(); throw e; }
          const id = nextId++;
          serverSessions.set(id, new ServerSession(sess));
          return { status: 0, id };
        } catch { return { status: 7 }; }
      }
      case "ssh_auth_next": {
        const ss = serverSessions.get(req.id);
        const pa = await ss.authNext();
        return { status: 0, kind: pa.kind,
          user: b64(Buffer.from(pa.user, "utf8")),
          secret: b64(Buffer.from(pa.secret, "utf8")),
          state: pa.state };
      }
      case "ssh_auth_accept": {
        await serverSessions.get(req.id).authAccept();
        return { status: 0 };
      }
      case "ssh_auth_deny": {
        await serverSessions.get(req.id).authDeny();
        return { status: 0 };
      }
      case "ssh_channel_accept": {
        const ss = serverSessions.get(req.id);
        try {
          const ch = await ss.channelAccept();
          const id = nextId++;
          channels.set(id, ch);
          return { status: 0, id };
        } catch { return { status: 6 }; }
      }
      case "ssh_channel_exec": {
        const ss = serverSessions.get(req.id);
        const r = await ss.channelExec();
        return { status: 0, kind: r.kind, command: b64(r.command) };
      }
      case "ssh_channel_write": {
        const ch = channels.get(req.id);
        try {
          const n = await ch.writeData(unb64(req.data), req.stream);
          return { status: 0, n };
        } catch { return { status: 6 }; }
      }
      case "ssh_channel_read": {
        const ch = channels.get(req.id);
        try {
          const data = await ch.readSome(Math.min(req.cap, 1048576));
          return { status: 0, data: b64(data) };
        } catch { return { status: 6 }; }
      }
      case "ssh_channel_send_exit": {
        const ch = channels.get(req.id);
        try {
          await ch.s.sendPacket(build(98, [u32buf(ch.peerId),
            strBuf("exit-status"), Buffer.from([0]),
            u32buf(req.code >>> 0)]));
          return { status: 0 };
        } catch { return { status: 6 }; }
      }
      case "ssh_channel_close": {
        const ch = channels.get(req.id);
        channels.delete(req.id);
        if (ch) await ch.close();
        return { status: 0 };
      }
      case "ssh_server_close": {
        const ss = serverSessions.get(req.id);
        serverSessions.delete(req.id);
        if (ss) { ss.pending = null; ss.sess.disconnect(); }
        return { status: 0 };
      }
      case "ssh_client_channel_open": {
        // peer-script helper: raw client channel for examples
        const c = clients.get(req.id);
        try {
          const ch = await clientOpenChannel(c.sess);
          const id = nextId++;
          channels.set(id, ch);
          return { status: 0, id };
        } catch { return { status: 6 }; }
      }
      case "ssh_client_channel_exec": {
        const ch = channels.get(req.id);
        try {
          await ch.request("exec", [strBuf(unb64(req.command))]);
          return { status: 0 };
        } catch { return { status: 6 }; }
      }
      case "ssh_sftp_serve": {
        // peer-script helper (not an SA surface): serve SFTP v3 on
        // the accepted channel against a filesystem root, for
        // examples/ssh_sftp.sa. Mirrors the wire shapes the
        // interp/wasm sftp client expects.
        const ss = serverSessions.get(req.id);
        const ch = ss.channel || await ss.channelAccept();
        for (;;) {
          const { req: rname, reader, wantReply } =
            await ch.serverRequest();
          if (rname === "subsystem") {
            const name = reader.string().toString("utf8");
            if (name === "sftp") {
              if (wantReply) await ch.reply(true);
              break;
            }
            if (wantReply) await ch.reply(false);
            continue;
          }
          if (wantReply) await ch.reply(true);
        }
        const root = req.root || "/tmp";
        const handles = new Map();
        let nextHandle = 1;
        const sendPkt = async (payload) => {
          await ch.writeData(
            Buffer.concat([u32buf(payload.length), payload]), 0);
        };
        const statusPkt = (id, code) =>
          build(101, [u32buf(id), u32buf(code), strBuf(""), strBuf("")]);
        for (;;) {
          let lenStr;
          try { lenStr = await ch.readExactly(4); }
          catch { return { status: 0 }; }
          const len = lenStr.readUInt32BE(0);
          const pkt = await ch.readExactly(len);
          const r = new Reader(pkt);
          const typ = r.u8();
          if (process.env.SSH_SFTP_DEBUG) console.error("sftp typ", typ);
          if (typ === 1) {
            await sendPkt(build(2, [u32buf(3)]));
            continue;
          }
          const id = r.u32();
          try {
            if (typ === 3) { // OPEN
              const path = r.string().toString("utf8");
              const flags = r.u32();
              const full = path.startsWith(root + "/") ? path
                : root + "/" + path.replace(/^\/+/, "");
              const mode = (flags & 0x2) ? "w+" : "r";
              const fd = fs.openSync(full, mode);
              const h = String(nextHandle++);
              handles.set(h, fd);
              await sendPkt(build(102, [u32buf(id), strBuf(h)]));
            } else if (typ === 4) { // CLOSE
              const h = r.string().toString("utf8");
              const fd = handles.get(h);
              if (fd !== undefined) { fs.closeSync(fd); handles.delete(h); }
              await sendPkt(statusPkt(id, 0));
            } else if (typ === 5) { // READ
              const h = r.string().toString("utf8");
              const hi = r.u32(), lo = r.u32(), want = r.u32();
              const offset = hi * 4294967296 + lo;
              const buf = Buffer.alloc(want);
              const n = fs.readSync(handles.get(h), buf, 0, want, offset);
              if (n === 0) await sendPkt(statusPkt(id, 1));
              else await sendPkt(build(103, [u32buf(id), strBuf(buf.subarray(0, n))]));
            } else if (typ === 6) { // WRITE
              const h = r.string().toString("utf8");
              const hi = r.u32(), lo = r.u32();
              const data = r.string();
              fs.writeSync(handles.get(h), data, 0, data.length,
                           hi * 4294967296 + lo);
              await sendPkt(statusPkt(id, 0));
            } else if (typ === 16 || typ === 7 || typ === 17) { // STAT / LSTAT
              const path = r.string().toString("utf8");
              if (typ === 16 && path === ".") {
                // OpenSSH REALPATH shares opcode 16 with STAT;
                // answer NAME for the "." probe its client sends
                await sendPkt(build(104, [u32buf(id), u32buf(1),
                  strBuf(root), strBuf(root), u32buf(0)]));
                continue;
              }
              const full = path.startsWith(root + "/") ? path
                : root + "/" + path.replace(/^\/+/, "");
              const st = fs.statSync(full);
              const perm = st.isDirectory() ? 0o040755 : 0o100644;
              const attrsTyp =
                ss.sess.peerVersion.includes("OpenSSH") ? 105 : 104;
              await sendPkt(build(attrsTyp, [u32buf(id), u32buf(1 | 4),
                ...u64Parts(st.size), u32buf(perm)]));
            } else {
              await sendPkt(statusPkt(id, 8));
            }
          } catch (e) {
            const code = e && e.code === "ENOENT" ? 2 : 4;
            await sendPkt(statusPkt(id, code));
          }
        }
      }
      default:
        return { status: 1 };
    }
  } catch (e) {
    if (e instanceof SshError) return { status: e.status };
    return { status: 6, message: String(e && e.message || e) };
  }
}
module.exports = { handle, parseEd25519KeyText, bcryptPbkdf,
                   edPubFromSeed, SshError };
