#!/usr/bin/env node
// Runs a repo's own pino + redact config against sentinel values and reports leaks.
// Usage: node redact-probe.js <repo-dir> [config-key=logger.redact] [NODE_ENV=prod]
// Read-only: loads <repo>/node_modules/pino and <repo>/node_modules/config.

const path = require('path');
const { Writable } = require('stream');

const repo = path.resolve(process.argv[2] || '.');
const configKey = process.argv[3] || 'logger.redact';
process.env.NODE_ENV = process.argv[4] || process.env.NODE_ENV || 'prod';
process.env.NODE_CONFIG_DIR = path.join(repo, 'config');
process.env.SUPPRESS_NO_CONFIG_WARNING = 'true';

const load = (name) => require(require.resolve(name, { paths: [repo] }));
const pino = load('pino');
const config = load('config');
const pinoVersion = load('pino/package.json').version;

const raw = config.has(configKey) ? config.get(configKey) : null;
const redact = Array.isArray(raw) ? { paths: raw } : raw || { paths: [] };
const paths = [...(redact.paths || [])];
const censor = redact.censor;

const KEYS = [
  'authorization', 'cookie', 'access-token', 'accessToken', 'refreshToken', 'token',
  'password', 'pin', 'otp', 'otacCode', 'signature', 'checksum', 'x-api-key', 'apiKey',
  'clientSecret', 'cardNumber', 'pan', 'cvv', 'email', 'phone', 'mobile', 'nric',
  'accountNo', 'accountNumber', 'address', 'firstName', 'fullName',
];
const DEPTHS = [0, 1, 2, 3, 4];
const nest = (depth, leaf) => {
  let obj = leaf;
  for (let i = depth; i > 0; i--) {
    obj = { [`l${i}`]: obj };
  }

  return obj;
};

const SHAPES = [
  ['inbound req.headers.authorization', (v) => ({ req: { headers: { authorization: v } } })],
  ['interceptor request.headers.authorization', (v) => ({ request: { headers: { authorization: v } } })],
  ['interceptor request.body.email', (v) => ({ request: { body: { email: v } } })],
  ['response.data.customer.email', (v) => ({ response: { data: { customer: { email: v } } } })],
  ['axios error.config.headers.authorization', (v) => ({ error: { config: { headers: { authorization: v } } } })],
  ['axios error.config.data (JSON string)', (v) => ({ error: { config: { data: JSON.stringify({ password: v }) } } })],
  ['axios error.response.data.email', (v) => ({ error: { response: { data: { email: v } } } })],
  ['kafka message.value.user.phone', (v) => ({ message: { value: { user: { phone: v } } } })],
  ['capitalised key Email', (v) => ({ user: { Email: v } })],
  ['value interpolated into msg', null],
];

let lines = [];
const sink = new Writable({
  write(chunk, _enc, cb) {
    lines.push(chunk.toString());
    cb();
  },
});
const logger = pino({ level: 'trace', base: undefined, timestamp: false, redact: { paths, censor } }, sink);
const leaks = (emit) => {
  lines = [];
  const sentinel = `SENTINEL${Math.random().toString(36).slice(2)}`;
  emit(sentinel);

  return lines.join('').includes(sentinel);
};

console.log(`# Redact probe: ${path.basename(repo)}`);
console.log(`pino ${pinoVersion}, NODE_ENV=${process.env.NODE_ENV}, key ${configKey}, ${paths.length} paths\n`);

if (redact.enabled === false || redact.enabled === 'false') {
  console.log('WARNING: redact.enabled is false in this environment, so the app applies none of these paths. Probe shows the result if it were on.\n');
}

if (paths.length === 0) {
  console.log(`No redact paths found at "${configKey}". Pass the right key as the 2nd argument.`);
}

console.log(`| key | ${DEPTHS.map((d) => `depth ${d}`).join(' | ')} |`);
console.log(`|---|${DEPTHS.map(() => '---').join('|')}|`);

for (const key of KEYS) {
  const cells = DEPTHS.map((d) => (leaks((v) => logger.info(nest(d, { [key]: v }), 'probe')) ? 'LEAK' : 'ok'));
  console.log(`| ${key} | ${cells.join(' | ')} |`);
}

console.log('\n| realistic shape | result |\n|---|---|');

for (const [name, build] of SHAPES) {
  const leaked = build ? leaks((v) => logger.info(build(v), 'probe')) : leaks((v) => logger.info(`user email ${v}`));
  console.log(`| ${name} | ${leaked ? 'LEAK' : 'ok'} |`);
}

console.log('\ndepth N = key nested under N plain objects, e.g. depth 2 is {l1:{l2:{key}}}.');
