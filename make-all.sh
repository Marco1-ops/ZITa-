#!/usr/bin/env bash
set -euo pipefail

echo "▶ كنخلق ff-panel + ff-app فـ: $(pwd)"
mkdir -p ff-panel ff-app

# ════════════════════════════════════════════════════════
#                        ff-panel
# ════════════════════════════════════════════════════════
cd ff-panel
mkdir -p src/middleware src/routes src/ai pipeline scripts \
         public/css public/js public/downloads native .github/workflows data
touch public/downloads/.gitkeep

cat > package.json <<'EOF'
{
  "name": "ff-panel",
  "version": "1.0.0",
  "private": true,
  "type": "module",
  "engines": { "node": ">=20" },
  "scripts": {
    "start": "node src/server.js",
    "dev": "node --watch src/server.js",
    "seed": "node scripts/seed.js"
  },
  "dependencies": {
    "adm-zip": "^0.5.16",
    "bcryptjs": "^2.4.3",
    "better-sqlite3": "^11.3.0",
    "cookie-parser": "^1.4.6",
    "dotenv": "^16.4.5",
    "express": "^4.19.2",
    "express-rate-limit": "^7.4.0",
    "helmet": "^7.1.0",
    "jsonwebtoken": "^9.0.2",
    "morgan": "^1.10.0",
    "multer": "^1.4.5-lts.1"
  }
}
EOF

cat > .env.example <<'EOF'
PORT=3000
NODE_ENV=production
JWT_SECRET=بدل-هاد-بشي-عشوائي-طويل
DB_FILE=./data/panel.db
ADMIN_USER=admin
ADMIN_PASS=ChangeMe123!
VENICE_API_KEY=
VENICE_MODEL=deepseek-v4-1-flash-uncensored
FF_PKG=com.dts.freefireth
KS_PASS=ffpanel
KS_ALIAS=ffpanel
UPDATE_WEBHOOK=
EOF

cat > .gitignore <<'EOF'
node_modules/
.env
data/
*.db
*.db-wal
*.db-shm
store/
public/downloads/*
!public/downloads/.gitkeep
native/build/
EOF

cat > Dockerfile <<'EOF'
FROM node:20-slim
WORKDIR /app
RUN apt-get update && apt-get install -y python3 make g++ openjdk-17-jre-headless \
    apktool zipalign apksigner && rm -rf /var/lib/apt/lists/*
COPY package*.json ./
RUN npm install --omit=dev
COPY . .
ENV NODE_ENV=production PORT=3000 DB_FILE=/data/panel.db
EXPOSE 3000
CMD ["node","src/server.js"]
EOF

cat > docker-compose.yml <<'EOF'
services:
  panel:
    build: .
    restart: unless-stopped
    ports: ["3000:3000"]
    env_file: .env
    volumes:
      - ./data:/app/data
      - ./public/downloads:/app/public/downloads
      - ./store:/app/store
EOF

cat > render.yaml <<'EOF'
services:
  - type: web
    name: ff-panel
    runtime: docker
    plan: starter
    region: frankfurt
    healthCheckPath: /api/health
    envVars:
      - key: NODE_ENV
        value: production
      - key: DB_FILE
        value: /data/panel.db
      - key: JWT_SECRET
        generateValue: true
      - key: ADMIN_USER
        value: admin
      - key: ADMIN_PASS
        generateValue: true
      - key: VENICE_API_KEY
        sync: false
    disk:
      name: data
      mountPath: /data
      sizeGB: 1
EOF

cat > railway.json <<'EOF'
{
  "build": { "builder": "DOCKERFILE", "dockerfilePath": "Dockerfile" },
  "deploy": {
    "healthcheckPath": "/api/health",
    "restartPolicyType": "ON_FAILURE",
    "restartPolicyMaxRetries": 5
  }
}
EOF

cat > .github/workflows/ci.yml <<'EOF'
name: CI
on: [push, pull_request]
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: 20 }
      - run: npm install
      - run: node -e "import('./src/db.js').then(()=>console.log('db ok'))"
EOF

cat > .github/workflows/watch.yml <<'EOF'
name: Watch & Build
on:
  schedule: [{ cron: "0 */6 * * *" }]
  workflow_dispatch:
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: 20 }
      - run: |
          sudo apt-get update
          sudo apt-get install -y apktool zipalign apksigner openjdk-17-jre-headless
      - run: npm install
      - run: mkdir -p native/build/arm64-v8a
      - name: pipeline
        env:
          JWT_SECRET: ${{ secrets.JWT_SECRET }}
          VENICE_API_KEY: ${{ secrets.VENICE_API_KEY }}
          UPDATE_WEBHOOK: ${{ secrets.UPDATE_WEBHOOK }}
        run: node pipeline/build.js
      - uses: softprops/action-gh-release@v2
        with:
          tag_name: build-${{ github.run_number }}
          files: public/downloads/*.apk
EOF

cat > src/config.js <<'EOF'
import 'dotenv/config';
export const config = {
  port: Number(process.env.PORT || 3000),
  isProd: process.env.NODE_ENV === 'production',
  jwtSecret: process.env.JWT_SECRET || 'dev-secret-change-me',
  dbFile: process.env.DB_FILE || './data/panel.db',
  adminUser: process.env.ADMIN_USER || 'admin',
  adminPass: process.env.ADMIN_PASS || 'ChangeMe123!',
  cookieName: 'ff_token',
};
EOF

cat > src/db.js <<'EOF'
import Database from 'better-sqlite3';
import fs from 'node:fs';
import path from 'node:path';
import { config } from './config.js';

const dir = path.dirname(config.dbFile);
if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });

export const db = new Database(config.dbFile);
db.pragma('journal_mode = WAL');

db.exec(`
CREATE TABLE IF NOT EXISTS users (id INTEGER PRIMARY KEY AUTOINCREMENT, username TEXT UNIQUE NOT NULL,
  password_hash TEXT NOT NULL, role TEXT NOT NULL DEFAULT 'user', banned INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT (datetime('now')));
CREATE TABLE IF NOT EXISTS keys (id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT UNIQUE NOT NULL,
  plan TEXT NOT NULL DEFAULT 'basic', user_id INTEGER, hwid TEXT, active INTEGER NOT NULL DEFAULT 1,
  expires_at TEXT, last_reset TEXT, created_at TEXT NOT NULL DEFAULT (datetime('now')), redeemed_at TEXT);
CREATE TABLE IF NOT EXISTS logs (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER,
  action TEXT NOT NULL, ip TEXT, created_at TEXT NOT NULL DEFAULT (datetime('now')));
CREATE TABLE IF NOT EXISTS reports (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, sha256 TEXT,
  arch TEXT, size INTEGER, status TEXT DEFAULT 'pending', summary TEXT, report_json TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now')));
CREATE TABLE IF NOT EXISTS offsets (id INTEGER PRIMARY KEY AUTOINCREMENT, report_id INTEGER NOT NULL,
  cls TEXT, method TEXT, rva TEXT, kind TEXT);
CREATE TABLE IF NOT EXISTS versions (id INTEGER PRIMARY KEY AUTOINCREMENT, version TEXT UNIQUE NOT NULL,
  sha256 TEXT, apk_path TEXT, status TEXT DEFAULT 'queued', log TEXT, changelog TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now')));
`);
EOF

cat > src/middleware/auth.js <<'EOF'
import jwt from 'jsonwebtoken';
import { config } from '../config.js';
import { db } from '../db.js';

export const sign = u => jwt.sign({ id: u.id, role: u.role }, config.jwtSecret, { expiresIn: '7d' });

export function authRequired(req, res, next) {
  const t = req.cookies?.[config.cookieName];
  if (!t) return res.status(401).json({ error: 'غير مسجل' });
  try {
    const p = jwt.verify(t, config.jwtSecret);
    const u = db.prepare('SELECT * FROM users WHERE id = ?').get(p.id);
    if (!u) return res.status(401).json({ error: 'حساب غير موجود' });
    if (u.banned) return res.status(403).json({ error: 'حساب محظور' });
    req.user = u;
    next();
  } catch { return res.status(401).json({ error: 'جلسة منتهية' }); }
}

export function adminRequired(req, res, next) {
  if (req.user?.role !== 'admin') return res.status(403).json({ error: 'أدمن فقط' });
  next();
}
EOF

cat > src/server.js <<'EOF'
import express from 'express';
import helmet from 'helmet';
import morgan from 'morgan';
import cookieParser from 'cookie-parser';
import rateLimit from 'express-rate-limit';
import bcrypt from 'bcryptjs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { config } from './config.js';
import { db } from './db.js';
import authRoutes from './routes/auth.js';
import keyRoutes from './routes/keys.js';
import clientRoutes from './routes/client.js';
import adminRoutes from './routes/admin.js';
import aiRoutes from './routes/ai.js';
import updateRoutes from './routes/updates.js';
import pageRoutes from './routes/pages.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

function ensureAdmin() {
  if (db.prepare('SELECT COUNT(*) c FROM users').get().c > 0) return;
  db.prepare("INSERT INTO users (username, password_hash, role) VALUES (?,?,'admin')")
    .run(config.adminUser, bcrypt.hashSync(config.adminPass, 10));
  console.log(`✅ أدمن تصاوب: ${config.adminUser}`);
}
ensureAdmin();

const app = express();
app.set('trust proxy', 1);
app.use(helmet({ contentSecurityPolicy: { directives: {
  defaultSrc: ["'self'"], scriptSrc: ["'self'"],
  styleSrc: ["'self'", "'unsafe-inline'"], imgSrc: ["'self'", 'data:'] } } }));
app.use(morgan('tiny'));
app.use(express.json({ limit: '100kb' }));
app.use(cookieParser());
app.use(rateLimit({ windowMs: 60000, max: 300 }));
app.use(express.static(path.join(__dirname, '..', 'public')));

app.use('/api/auth', authRoutes);
app.use('/api/keys', keyRoutes);
app.use('/api/client', clientRoutes);
app.use('/api/admin', adminRoutes);
app.use('/api/ai', aiRoutes);
app.use('/api/updates', updateRoutes);
app.use(pageRoutes);
app.get('/api/health', (_, res) => res.json({ ok: true }));
app.use((err, req, res, _n) => { console.error(err); res.status(500).json({ error: 'خطأ داخلي' }); });

app.listen(config.port, () => console.log(`🔥 http://localhost:${config.port}`));
EOF

cat > src/routes/auth.js <<'EOF'
import { Router } from 'express';
import bcrypt from 'bcryptjs';
import rateLimit from 'express-rate-limit';
import { db } from '../db.js';
import { config } from '../config.js';
import { sign, authRequired } from '../middleware/auth.js';

const r = Router();
const lim = rateLimit({ windowMs: 600000, max: 20 });
const ck = (res, t) => res.cookie(config.cookieName, t, {
  httpOnly: true, sameSite: 'lax', secure: config.isProd, maxAge: 7 * 864e5 });

r.post('/register', lim, (req, res) => {
  const { username, password } = req.body || {};
  if (!username || !password || username.length < 3 || password.length < 6)
    return res.status(400).json({ error: 'الاسم 3 حروف وكلمة السر 6' });
  if (db.prepare('SELECT 1 FROM users WHERE username = ?').get(username))
    return res.status(409).json({ error: 'الاسم مستعمل' });
  const i = db.prepare('INSERT INTO users (username,password_hash) VALUES (?,?)')
    .run(username, bcrypt.hashSync(password, 10));
  const u = db.prepare('SELECT * FROM users WHERE id = ?').get(i.lastInsertRowid);
  ck(res, sign(u));
  res.json({ ok: true, user: { id: u.id, username: u.username, role: u.role } });
});

r.post('/login', lim, (req, res) => {
  const { username, password } = req.body || {};
  const u = db.prepare('SELECT * FROM users WHERE username = ?').get(username || '');
  if (!u || !bcrypt.compareSync(password || '', u.password_hash))
    return res.status(401).json({ error: 'بيانات غلط' });
  if (u.banned) return res.status(403).json({ error: 'محظور' });
  ck(res, sign(u));
  res.json({ ok: true, user: { id: u.id, username: u.username, role: u.role } });
});

r.post('/logout', (_, res) => { res.clearCookie(config.cookieName); res.json({ ok: true }); });
r.get('/me', authRequired, (req, res) =>
  res.json({ user: { id: req.user.id, username: req.user.username, role: req.user.role } }));

export default r;
EOF

cat > src/routes/keys.js <<'EOF'
import { Router } from 'express';
import { db } from '../db.js';
import { authRequired } from '../middleware/auth.js';

const r = Router();
r.use(authRequired);

r.get('/', (req, res) => res.json({ keys: db.prepare(
  'SELECT id,code,plan,hwid,active,expires_at,last_reset FROM keys WHERE user_id=? ORDER BY id DESC'
).all(req.user.id) }));

r.post('/redeem', (req, res) => {
  const code = String(req.body?.code || '').trim().toUpperCase();
  const k = db.prepare('SELECT * FROM keys WHERE code = ?').get(code);
  if (!k) return res.status(404).json({ error: 'مفتاح غير موجود' });
  if (k.user_id) return res.status(409).json({ error: 'مستعمل' });
  if (!k.active) return res.status(409).json({ error: 'معطل' });
  db.prepare("UPDATE keys SET user_id=?, redeemed_at=datetime('now') WHERE id=?").run(req.user.id, k.id);
  db.prepare('INSERT INTO logs (user_id,action,ip) VALUES (?,?,?)').run(req.user.id, `redeem:${code}`, req.ip);
  res.json({ ok: true });
});

r.post('/:id/reset-hwid', (req, res) => {
  const k = db.prepare('SELECT * FROM keys WHERE id=? AND user_id=?').get(req.params.id, req.user.id);
  if (!k) return res.status(404).json({ error: 'ما كاينش' });
  if (k.last_reset) {
    const w = 864e5 - (Date.now() - new Date(k.last_reset + 'Z').getTime());
    if (w > 0) return res.status(429).json({ error: `صبر ${Math.ceil(w / 36e5)} ساعة` });
  }
  db.prepare("UPDATE keys SET hwid=NULL, last_reset=datetime('now') WHERE id=?").run(k.id);
  res.json({ ok: true });
});

export default r;
EOF

cat > src/routes/client.js <<'EOF'
import { Router } from 'express';
import rateLimit from 'express-rate-limit';
import { db } from '../db.js';

const r = Router();
r.use(rateLimit({ windowMs: 60000, max: 60 }));

r.post('/validate', (req, res) => {
  const code = String(req.body?.key || '').trim().toUpperCase();
  const hwid = String(req.body?.hwid || '').trim();
  if (!code || !hwid) return res.json({ valid: false, reason: 'missing_params' });
  const k = db.prepare('SELECT * FROM keys WHERE code=?').get(code);
  if (!k || !k.active) return res.json({ valid: false, reason: 'invalid_key' });
  if (k.expires_at && new Date(k.expires_at + 'Z') < new Date())
    return res.json({ valid: false, reason: 'expired' });
  if (!k.hwid) db.prepare('UPDATE keys SET hwid=? WHERE id=?').run(hwid, k.id);
  else if (k.hwid !== hwid) return res.json({ valid: false, reason: 'hwid_mismatch' });
  db.prepare('INSERT INTO logs (user_id,action,ip) VALUES (?,?,?)').run(k.user_id, `auth:${code}`, req.ip);
  res.json({ valid: true, plan: k.plan, expires_at: k.expires_at });
});

export default r;
EOF

cat > src/routes/admin.js <<'EOF'
import { Router } from 'express';
import crypto from 'node:crypto';
import { db } from '../db.js';
import { authRequired, adminRequired } from '../middleware/auth.js';

const r = Router();
r.use(authRequired, adminRequired);
const gen = () => `FF-${[...Array(3)].map(() => crypto.randomBytes(2).toString('hex').toUpperCase()).join('-')}`;

r.get('/stats', (_, res) => res.json({
  users: db.prepare('SELECT COUNT(*) c FROM users').get().c,
  keys: db.prepare('SELECT COUNT(*) c FROM keys').get().c,
  active_keys: db.prepare("SELECT COUNT(*) c FROM keys WHERE active=1 AND (expires_at IS NULL OR expires_at>datetime('now'))").get().c,
  hits: db.prepare("SELECT COUNT(*) c FROM logs WHERE action LIKE 'auth:%'").get().c,
}));

r.get('/users', (_, res) => res.json({ users: db.prepare(
  'SELECT id,username,role,banned,created_at FROM users ORDER BY id DESC LIMIT 500').all() }));

r.patch('/users/:id', (req, res) => {
  const u = db.prepare('SELECT * FROM users WHERE id=?').get(req.params.id);
  if (!u) return res.status(404).json({ error: 'ما كاينش' });
  db.prepare('UPDATE users SET banned=?, role=? WHERE id=?')
    .run(req.body?.banned === undefined ? u.banned : (req.body.banned ? 1 : 0), req.body?.role || u.role, u.id);
  res.json({ ok: true });
});

r.get('/keys', (_, res) => res.json({ keys: db.prepare(
  'SELECT k.*,u.username FROM keys k LEFT JOIN users u ON u.id=k.user_id ORDER BY k.id DESC LIMIT 500').all() }));

r.post('/keys', (req, res) => {
  const c = Math.min(Number(req.body?.count) || 1, 100);
  const d = Number(req.body?.days) || 30;
  const p = String(req.body?.plan || 'basic');
  const st = db.prepare("INSERT INTO keys (code,plan,expires_at) VALUES (?,?,datetime('now',?))");
  const out = [];
  for (let i = 0; i < c; i++) { const k = gen(); st.run(k, p, `+${d} days`); out.push(k); }
  res.json({ ok: true, keys: out });
});

r.delete('/keys/:id', (req, res) => {
  db.prepare('UPDATE keys SET active=0 WHERE id=?').run(req.params.id);
  res.json({ ok: true });
});

r.get('/logs', (_, res) => res.json({ logs: db.prepare('SELECT * FROM logs ORDER BY id DESC LIMIT 300').all() }));

export default r;
EOF

cat > src/routes/ai.js <<'EOF'
import { Router } from 'express';
import multer from 'multer';
import fs from 'node:fs';
import { db } from '../db.js';
import { authRequired, adminRequired } from '../middleware/auth.js';
import { analyze } from '../ai/analyzer.js';
import { patchScript } from '../ai/patchgen.js';

const r = Router();
r.use(authRequired, adminRequired);
const dir = './data/uploads';
fs.mkdirSync(dir, { recursive: true });
const up = multer({ dest: dir, limits: { fileSize: 900 * 1024 * 1024 } });

r.post('/analyze', up.single('file'), async (req, res) => {
  if (!req.file) return res.status(400).json({ error: 'ما وصلش ملف' });
  try {
    const o = await analyze(req.file.path, req.file.originalname);
    fs.unlink(req.file.path, () => {});
    res.json({ id: o.id, report: o.report });
  } catch (e) { console.error(e); res.status(500).json({ error: 'فشل' }); }
});

r.get('/reports', (_, res) => res.json({ reports: db.prepare(
  'SELECT id,name,arch,size,status,created_at FROM reports ORDER BY id DESC LIMIT 200').all() }));

r.get('/reports/:id', (req, res) => {
  const x = db.prepare('SELECT * FROM reports WHERE id=?').get(req.params.id);
  if (!x) return res.status(404).json({ error: 'ما كاينش' });
  res.json({ report: x });
});

r.get('/reports/:id/patch.py', (req, res) => {
  const x = db.prepare('SELECT * FROM reports WHERE id=?').get(req.params.id);
  if (!x) return res.status(404).end();
  res.setHeader('Content-Disposition', `attachment; filename="patch_${x.id}.py"`);
  res.type('text/plain').send(patchScript(JSON.parse(x.report_json)));
});

export default r;
EOF

cat > src/routes/updates.js <<'EOF'
import { Router } from 'express';
import { db } from '../db.js';
import { authRequired } from '../middleware/auth.js';

const r = Router();

r.get('/latest', (_, res) => {
  const v = db.prepare("SELECT version,sha256,changelog,created_at FROM versions WHERE status='ready' ORDER BY id DESC LIMIT 1").get();
  if (!v) return res.status(404).json({ error: 'ما كاين حتى تحديث' });
  res.json({ ...v, url: `/downloads/FFMod-${v.version}.apk` });
});

r.get('/check', (req, res) => {
  const v = db.prepare("SELECT version FROM versions WHERE status='ready' ORDER BY id DESC LIMIT 1").get();
  res.json({ update: !!v && v.version !== String(req.query.version || ''), latest: v?.version || null });
});

r.get('/versions', authRequired, (_, res) => res.json({ versions: db.prepare(
  'SELECT id,version,status,created_at FROM versions ORDER BY id DESC LIMIT 100').all() }));

export default r;
EOF

cat > src/routes/pages.js <<'EOF'
import { Router } from 'express';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const pub = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', '..', 'public');
const r = Router();
for (const [route, file] of [['/', 'index.html'], ['/login', 'login.html'],
  ['/dashboard', 'dashboard.html'], ['/admin', 'admin.html'], ['/ai', 'ai.html']])
  r.get(route, (_, res) => res.sendFile(path.join(pub, file)));
export default r;
EOF

cat > src/ai/prompt.js <<'EOF'
export const SYSTEM = `أنت مهندس Reverse Engineering فـ Unity IL2CPP. كتحلل ملفات فري فاير باش تطلع مود.
عطي JSON صافي. ما تخترعش أوفست: إلا ما كاين دليل حط rva=null. سمّي كل فحص حماية وباسو.`;
export const schema = `{"engine":{"unity_version":"","il2cpp":true,"arch":[]},
"anti_cheat":[{"lib":"","check":"","where":"","bypass":""}],
"features":{"fly":{"class":"","method":"","rva":null,"how":""},"esp":{"class":"","rva":null,"how":""},
"aimbot":{"class":"","rva":null,"how":""},"red_glow":{"how":""},"reveal":{"how":""}},
"patches":[{"file":"","offset_hex":"","orig_hex":"","new_hex":"","why":""}],
"bypass_steps":[],"risks":[],"next_actions":[]}`;
EOF

cat > src/ai/patchgen.js <<'EOF'
export function patchScript(rep) {
  const l = (rep.patches || []).map(p =>
    `    patch(${JSON.stringify(p.file)}, ${p.offset_hex}, bytes.fromhex("${p.new_hex}"), ${JSON.stringify(p.why || '')})`);
  return `#!/usr/bin/env python3
import shutil
from pathlib import Path

def patch(path, off, new, why):
    p = Path(path)
    if not p.exists(): print("!!", path); return
    shutil.copy(p, str(p) + ".bak")
    d = bytearray(p.read_bytes()); o = int(off, 16)
    d[o:o+len(new)] = new
    p.write_bytes(d); print("OK", path, hex(o), why)

if __name__ == "__main__":
${l.length ? l.join('\n') : '    print("ما كاين حتى باتش")'}
`;
}
EOF

cat > src/ai/analyzer.js <<'EOF'
import fs from 'node:fs';
import crypto from 'node:crypto';
import AdmZip from 'adm-zip';
import { db } from '../db.js';
import { SYSTEM, schema } from './prompt.js';

const T = ['Player','LocalPlayer','PlayerNetwork','GameFacade','MatchGame','Camera','Transform',
  'Position','gravity','IsDead','Health','AimAssist','Fire','WorldToScreen'];
const A = ['frida','magisk','xposed','ptrace','anogs','anort','emulator','substrate','gameguardian','checksum','signature'];
const sha = b => crypto.createHash('sha256').update(b).digest('hex');

const elf = b => (b.length > 20 && b.readUInt32BE(0) === 0x7f454c46)
  ? { arch: b.readUInt16LE(18) === 0xb7 ? 'arm64-v8a' : 'armeabi-v7a' } : null;

function scan(b) {
  const t = b.toString('latin1'), o = {};
  for (const k of A) { const n = (t.match(new RegExp(k, 'gi')) || []).length; if (n) o[k] = n; }
  return o;
}

function dump(cs) {
  const out = [], re = /\/\/ RVA: (0x[0-9A-Fa-f]+) Offset: (0x[0-9A-Fa-f]+)[\s\S]{0,400}?\b(\w+)\s*\(/g;
  let m;
  while ((m = re.exec(cs)) && out.length < 4000)
    if (T.some(x => m[3].toLowerCase().includes(x.toLowerCase()))) out.push({ method: m[3], rva: m[1] });
  return out;
}

export async function analyze(fp, name) {
  const buf = fs.readFileSync(fp);
  const info = { name, sha256: sha(buf), size: buf.length, arch: null, files: [], strings: {}, dump: [], meta: null };

  if (/\.(apk|zip)$/i.test(name)) {
    for (const e of new AdmZip(fp).getEntries()) {
      if (/lib\/(arm64-v8a|armeabi-v7a)\/(libil2cpp|libanogs|libanort)\.so$/.test(e.entryName)) {
        const d = e.getData(), el = elf(d);
        info.files.push({ path: e.entryName, size: d.length, arch: el?.arch || '?' });
        if (el) info.arch = el.arch;
        if (/anogs|anort/.test(e.entryName)) info.strings[e.entryName] = scan(d);
      }
      if (/global-metadata\.dat$/.test(e.entryName)) info.meta = { size: e.header.size };
      if (/dump\.cs$/.test(e.entryName)) info.dump = dump(e.getData().toString('utf8'));
    }
  } else if (/\.so$/i.test(name)) { info.arch = elf(buf)?.arch || '?'; info.strings.libil2cpp = scan(buf); }
  else if (/\.cs$/i.test(name)) info.dump = dump(buf.toString('utf8'));

  const rep = await ask(info);
  const id = db.prepare('INSERT INTO reports (name,sha256,arch,size,status,summary,report_json) VALUES (?,?,?,?,?,?,?)')
    .run(name, info.sha256, info.arch, info.size, 'done', rep.engine?.unity_version || '', JSON.stringify(rep)).lastInsertRowid;
  for (const [f, o] of Object.entries(rep.features || {}))
    if (o?.rva) db.prepare('INSERT INTO offsets (report_id,cls,method,rva,kind) VALUES (?,?,?,?,?)')
      .run(id, o.class || '', o.method || f, o.rva, f);
  return { id, report: rep };
}

async function ask(info) {
  const key = process.env.VENICE_API_KEY;
  if (!key) return heur(info);
  try {
    const r = await fetch('https://api.venice.ai/api/v1/chat/completions', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${key}` },
      body: JSON.stringify({
        model: process.env.VENICE_MODEL || 'deepseek-v4-1-flash-uncensored', temperature: 0.2,
        response_format: { type: 'json_object' },
        messages: [{ role: 'system', content: SYSTEM + '\n' + schema },
          { role: 'user', content: JSON.stringify({ arch: info.arch, libs: info.files,
            anti: info.strings, meta: !!info.meta, dump: info.dump.slice(0, 120) }) }],
      }),
    });
    if (!r.ok) return heur(info);
    return JSON.parse((await r.json()).choices[0].message.content);
  } catch { return heur(info); }
}

function heur(i) {
  return {
    engine: { unity_version: '?', il2cpp: !!i.meta, arch: i.arch ? [i.arch] : [] },
    anti_cheat: Object.keys(i.strings).flatMap(l => Object.keys(i.strings[l])
      .map(k => ({ lib: l, check: k, where: 'strings', bypass: 'راجع ANTI_CHEAT.md' }))),
    features: {
      fly: { class: 'Player', method: 'set_Position', rva: null, how: 'hook +Y' },
      esp: { class: 'Camera', method: 'WorldToScreenPoint', rva: null, how: 'w2s' },
      aimbot: { class: 'AimAssist', rva: null, how: 'أقرب هدف' },
      red_glow: { how: 'outline' }, reveal: { how: 'ESP' },
    },
    patches: [], bypass_steps: ['Il2CppDumper'], risks: ['الأوفست كيتبدل'], next_actions: ['ارفع dump.cs'],
  };
}
EOF

cat > pipeline/config.js <<'EOF'
import 'dotenv/config';
export const cfg = {
  pkg: process.env.FF_PKG || 'com.dts.freefireth',
  workDir: './store', outDir: './public/downloads',
  keystore: process.env.KEYSTORE || './store/release.keystore',
  ksPass: process.env.KS_PASS || 'ffpanel', ksAlias: process.env.KS_ALIAS || 'ffpanel',
  webhook: process.env.UPDATE_WEBHOOK || '', nativeLib: './native/build/arm64-v8a/libffmod.so',
};
EOF

cat > pipeline/version.js <<'EOF'
import fs from 'node:fs';
import { cfg } from './config.js';

export async function latestVersion() {
  const r = await fetch(`https://apkpure.com/${cfg.pkg.replace(/\./g, '-')}`,
    { headers: { 'User-Agent': 'Mozilla/5.0' } });
  const m = (await r.text()).match(/(\d+\.\d+\.\d+)/);
  if (!m) throw new Error('ما لقيتش النسخة');
  return m[1];
}

export async function downloadApk(v) {
  fs.mkdirSync(cfg.workDir, { recursive: true });
  const f = `${cfg.workDir}/${cfg.pkg}-${v}.apk`;
  if (fs.existsSync(f)) return f;
  const r = await fetch(`https://d.apkpure.com/b/APK/${cfg.pkg}?version=latest`,
    { headers: { 'User-Agent': 'Mozilla/5.0' } });
  if (!r.ok) throw new Error('فشل التحميل');
  fs.writeFileSync(f, Buffer.from(await r.arrayBuffer()));
  return f;
}
EOF

cat > pipeline/refind.js <<'EOF'
export function refind(buf, hex) {
  const sig = Buffer.from(hex, 'hex');
  if (!sig.length) return null;
  const hits = []; let i = -1;
  while ((i = buf.indexOf(sig, i + 1)) !== -1) { hits.push(i); if (hits.length > 4) break; }
  return hits.length === 1 ? hits[0] : null;
}
EOF

cat > pipeline/patch.js <<'EOF'
import fs from 'node:fs';
import { refind } from './refind.js';
export const STUB_GRAVITY_ZERO = 'e003271ee103271ee203271ec0035fd6';

export function applyPatches(so, patches) {
  const out = Buffer.from(fs.readFileSync(so));
  const log = [];
  for (const p of patches) {
    let o = p.offset ? parseInt(p.offset, 16) : (p.sig ? refind(out, p.sig) : null);
    if (o === null) { log.push({ ...p, applied: false }); continue; }
    Buffer.from(p.hex, 'hex').copy(out, o);
    log.push({ ...p, offset: '0x' + o.toString(16), applied: true });
  }
  fs.writeFileSync(so, out);
  return log;
}
EOF

cat > pipeline/inject.js <<'EOF'
import { execSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
const sh = c => execSync(c, { stdio: 'inherit' });

export function inject(apk, work, lib) {
  const d = path.join(work, 'decoded');
  fs.rmSync(d, { recursive: true, force: true });
  sh(`apktool d -f -o ${d} ${apk}`);

  const ld = path.join(d, 'lib', 'arm64-v8a');
  fs.mkdirSync(ld, { recursive: true });
  fs.copyFileSync(lib, path.join(ld, 'libffmod.so'));

  const mf = path.join(d, 'AndroidManifest.xml');
  let x = fs.readFileSync(mf, 'utf8');
  if (!x.includes('SYSTEM_ALERT_WINDOW'))
    x = x.replace('</manifest>', '  <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW"/>\n</manifest>');
  x = x.replace(/android:extractNativeLibs="[^"]*"/, 'android:extractNativeLibs="true"');
  fs.writeFileSync(mf, x);

  const walk = p => fs.readdirSync(p, { withFileTypes: true }).flatMap(e => {
    const q = path.join(p, e.name);
    return e.isDirectory() ? walk(q) : (e.name === 'MainActivity.smali' ? [q] : []);
  });
  const main = walk(path.join(d, 'smali'))[0];
  if (!main) throw new Error('MainActivity.smali ملقاش');
  const s = fs.readFileSync(main, 'utf8');
  fs.writeFileSync(main, s.replace(/(\.method[^\n]*onCreate\(Landroid\/os\/Bundle;\)V\n)/,
    '$1\n    const-string v0, "ffmod"\n    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)V\n'));

  const out = path.join(work, 'patched-unsigned.apk');
  sh(`apktool b ${d} -o ${out}`);
  return out;
}
EOF

cat > pipeline/sign.js <<'EOF'
import { execSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { cfg } from './config.js';
const sh = c => execSync(c, { stdio: 'inherit' });

export function sign(inApk, name) {
  if (!fs.existsSync(cfg.keystore)) {
    fs.mkdirSync(path.dirname(cfg.keystore), { recursive: true });
    sh(`keytool -genkeypair -v -keystore ${cfg.keystore} -alias ${cfg.ksAlias} -keyalg RSA \
        -keysize 2048 -validity 10000 -storepass ${cfg.ksPass} -keypass ${cfg.ksPass} -dname "CN=FFPanel"`);
  }
  const al = inApk.replace(/\.apk$/, '-al.apk');
  const out = path.join(cfg.outDir, name);
  sh(`zipalign -f -p 4 ${inApk} ${al}`);
  sh(`apksigner sign --ks ${cfg.keystore} --ks-pass pass:${cfg.ksPass} --out ${out} ${al}`);
  return out;
}
EOF

cat > pipeline/build.js <<'EOF'
import fs from 'node:fs';
import crypto from 'node:crypto';
import { db } from '../src/db.js';
import { cfg } from './config.js';
import { latestVersion, downloadApk } from './version.js';
import { analyze } from '../src/ai/analyzer.js';
import { inject } from './inject.js';
import { sign } from './sign.js';

export async function run(force) {
  const v = force || await latestVersion();
  if (db.prepare('SELECT 1 FROM versions WHERE version=?').get(v)) return { skipped: true, version: v };

  const id = db.prepare('INSERT INTO versions (version,status) VALUES (?,?)').run(v, 'running').lastInsertRowid;
  const log = m => { console.log(m); db.prepare("UPDATE versions SET log=COALESCE(log,'')||? WHERE id=?").run(m + '\n', id); };

  try {
    log('تحميل ' + v);
    const apk = await downloadApk(v);
    log('تحليل AI');
    const { report } = await analyze(apk, `${v}.apk`);
    log('حماية: ' + (report.anti_cheat || []).map(a => a.check).join(','));

    fs.mkdirSync(cfg.workDir, { recursive: true });
    const work = fs.mkdtempSync(cfg.workDir + '/b-');
    log('حقن');
    const un = inject(apk, work, cfg.nativeLib);
    log('توقيع');
    const out = sign(un, `FFMod-${v}.apk`);
    const h = crypto.createHash('sha256').update(fs.readFileSync(out)).digest('hex');

    db.prepare("UPDATE versions SET status='ready', apk_path=?, sha256=?, changelog=? WHERE id=?")
      .run(out, h, `نسخة ${v}`, id);
    log('✅ ' + out);

    if (cfg.webhook) await fetch(cfg.webhook, { method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ text: `🔥 تحديث ${v}\n${h}` }) }).catch(() => {});
    return { id, version: v, out, hash: h };
  } catch (e) {
    log('❌ ' + e.message);
    db.prepare("UPDATE versions SET status='failed' WHERE id=?").run(id);
    throw e;
  }
}

if (process.argv[1].endsWith('build.js')) run(process.argv[2]).catch(() => process.exit(1));
EOF

cat > scripts/seed.js <<'EOF'
import bcrypt from 'bcryptjs';
import { db } from '../src/db.js';
import { config } from '../src/config.js';
if (db.prepare('SELECT 1 FROM users WHERE username=?').get(config.adminUser)) console.log('كاين');
else {
  db.prepare("INSERT INTO users (username,password_hash,role) VALUES (?,?,'admin')")
    .run(config.adminUser, bcrypt.hashSync(config.adminPass, 10));
  console.log('✅ ' + config.adminUser);
}
EOF

# ── الواجهات ──
cat > public/css/style.css <<'EOF'
:root{--bg:#080b0f;--card:#101820;--line:#1d2b36;--neon:#00ff9d;--txt:#d7e6f0;--dim:#6b8496}
*{box-sizing:border-box;margin:0;padding:0;font-family:system-ui,sans-serif}
body{background:var(--bg);color:var(--txt);padding:24px}
.wrap{max-width:1000px;margin:0 auto}
h1{font-size:clamp(22px,5vw,38px)}h1 span{color:var(--neon)}
.card{background:var(--card);border:1px solid var(--line);border-radius:14px;padding:20px;margin-bottom:16px}
.btn{display:inline-block;background:var(--neon);color:#04120c;border:0;padding:11px 18px;border-radius:9px;font-weight:700;cursor:pointer;text-decoration:none}
.btn.ghost{background:transparent;color:var(--neon);border:1px solid var(--neon)}
.btn.danger{background:#ff4d5e;color:#fff}
input,select,textarea{width:100%;background:#0a1017;border:1px solid var(--line);color:var(--txt);padding:11px;border-radius:9px;margin-bottom:10px}
table{width:100%;border-collapse:collapse;font-size:14px}
th,td{text-align:left;padding:9px;border-bottom:1px solid var(--line)}
th{color:var(--dim);font-size:11px}
code{color:var(--neon);font-family:monospace}
.row{display:flex;gap:10px;flex-wrap:wrap;align-items:center}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:12px}
.stat{background:#0b141b;border:1px solid var(--line);border-radius:12px;padding:16px}
.stat b{display:block;font-size:26px;color:var(--neon)}
.muted{color:var(--dim);font-size:13px}
nav{display:flex;gap:14px;margin-bottom:22px;padding-bottom:14px;border-bottom:1px solid var(--line);flex-wrap:wrap}
nav a{color:var(--dim);text-decoration:none;font-size:14px}
EOF

cat > public/js/app.js <<'EOF'
async function guard(role){
  const r = await fetch('/api/auth/me');
  if (!r.ok) { location.href = '/login'; throw new Error('no'); }
  const { user } = await r.json();
  if (role === 'admin' && user.role !== 'admin') { location.href = '/dashboard'; throw new Error('no'); }
  return user;
}
async function out(){ await fetch('/api/auth/logout',{method:'POST'}); location.href='/'; }
EOF

cat > public/index.html <<'EOF'
<!DOCTYPE html><html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>FF PANEL</title>
<link rel="stylesheet" href="/css/style.css"></head><body><div class="wrap">
<h1>FF <span>PANEL</span></h1><p class="muted" style="margin:8px 0 22px">مفاتيح + تحديثات</p>
<div class="card"><h3>التحميل</h3><p class="muted" style="margin:10px 0">حط الملف فـ public/downloads/</p>
<a class="btn" href="/downloads/FFMod.apk" download>تحميل</a></div>
<div class="card"><div class="row"><a class="btn ghost" href="/login">دخول</a>
<a class="btn ghost" href="/dashboard">لوحتي</a></div></div></div></body></html>
EOF

cat > public/login.html <<'EOF'
<!DOCTYPE html><html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>دخول</title>
<link rel="stylesheet" href="/css/style.css"></head><body><div class="wrap" style="max-width:420px;margin-top:60px">
<div class="card"><h3 style="margin-bottom:14px">دخول / تسجيل</h3>
<input id="u" placeholder="الاسم"><input id="p" type="password" placeholder="كلمة السر">
<div class="row"><button class="btn" onclick="s('login')">دخول</button>
<button class="btn ghost" onclick="s('register')">تسجيل</button></div>
<p class="muted" id="m" style="margin-top:12px"></p></div></div>
<script>
async function s(k){
  const r = await fetch('/api/auth/'+k,{method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({username:u.value.trim(),password:p.value})});
  const d = await r.json();
  if(r.ok) location.href = d.user.role==='admin'?'/admin':'/dashboard'; else m.textContent=d.error;
}
</script></body></html>
EOF

cat > public/dashboard.html <<'EOF'
<!DOCTYPE html><html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>لوحتي</title>
<link rel="stylesheet" href="/css/style.css"></head><body><div class="wrap">
<nav><a href="/">الرئيسية</a><a href="/dashboard">لوحتي</a><a id="a" href="/admin" hidden>أدمن</a>
<a href="#" onclick="out()">خروج</a></nav><h2 style="margin-bottom:14px">مفاتيحي</h2>
<div class="card"><div class="row"><input id="c" placeholder="FF-XXXX-XXXX-XXXX" style="flex:1;margin:0">
<button class="btn" onclick="rd()">تفعيل</button></div><p class="muted" id="m" style="margin-top:10px"></p></div>
<div class="card"><table><thead><tr><th>مفتاح</th><th>باقة</th><th>ينتهي</th><th>HWID</th><th></th></tr></thead>
<tbody id="tb"></tbody></table></div></div><script src="/js/app.js"></script><script>
guard().then(async me=>{
  if(me.role==='admin') a.hidden=false;
  const d = await (await fetch('/api/keys')).json();
  tb.innerHTML = d.keys.map(k=>`<tr><td><code>${k.code}</code></td><td>${k.plan}</td><td>${k.expires_at||'—'}</td>
    <td>${k.hwid?'🔒':'حر'}</td><td>${k.hwid?`<button class="btn ghost" onclick="rs(${k.id})">تصفير</button>`:''}</td></tr>`
  ).join('') || '<tr><td colspan="5" class="muted">ما عندكش</td></tr>';
});
async function rd(){
  const r = await fetch('/api/keys/redeem',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({code:c.value})});
  const d = await r.json(); m.textContent = r.ok?'✅':d.error; if(r.ok) setTimeout(()=>location.reload(),700);
}
async function rs(id){
  const r = await fetch(`/api/keys/${id}/reset-hwid`,{method:'POST'});
  const d = await r.json(); m.textContent = r.ok?'✅':d.error; if(r.ok) setTimeout(()=>location.reload(),700);
}
</script></body></html>
EOF

cat > public/admin.html <<'EOF'
<!DOCTYPE html><html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>أدمن</title>
<link rel="stylesheet" href="/css/style.css"></head><body><div class="wrap">
<nav><a href="/">الرئيسية</a><a href="/ai">AI</a><a href="#" onclick="out()">خروج</a></nav>
<h2 style="margin-bottom:14px">لوحة التحكم</h2><div class="grid" id="st"></div>
<div class="card" style="margin-top:16px"><h4>توليد مفاتيح</h4>
<div class="row"><input id="n" type="number" value="5" style="max-width:100px">
<input id="d" type="number" value="30" style="max-width:110px">
<select id="pl" style="max-width:140px"><option>basic</option><option>pro</option><option>vip</option></select>
<button class="btn" onclick="gen()">توليد</button></div>
<textarea id="o" readonly style="height:110px;margin-top:10px;font-family:monospace"></textarea></div>
<div class="card"><h4>المستخدمين</h4><table><thead><tr><th>ID</th><th>اسم</th><th>دور</th><th>حالة</th><th></th></tr></thead>
<tbody id="us"></tbody></table></div>
<div class="card"><h4>المفاتيح</h4><table><thead><tr><th>مفتاح</th><th>صاحب</th><th>باقة</th><th>ينتهي</th><th></th></tr></thead>
<tbody id="ks"></tbody></table></div></div><script src="/js/app.js"></script><script>
guard('admin').then(async()=>{
  const s = await (await fetch('/api/admin/stats')).json();
  st.innerHTML = `<div class="stat"><b>${s.users}</b>مستخدمين</div><div class="stat"><b>${s.keys}</b>مفاتيح</div>
    <div class="stat"><b>${s.active_keys}</b>نشيطة</div><div class="stat"><b>${s.hits}</b>تفعيلات</div>`;
  const u = await (await fetch('/api/admin/users')).json();
  us.innerHTML = u.users.map(x=>`<tr><td>${x.id}</td><td>${x.username}</td><td>${x.role}</td>
    <td>${x.banned?'⛔':'✅'}</td><td><button class="btn ghost" onclick="bn(${x.id},${x.banned?0:1})">${x.banned?'فك':'حظر'}</button></td></tr>`).join('');
  const k = await (await fetch('/api/admin/keys')).json();
  ks.innerHTML = k.keys.map(x=>`<tr><td><code>${x.code}</code></td><td>${x.username||'—'}</td><td>${x.plan}</td>
    <td>${x.expires_at||'—'}</td><td><button class="btn danger" onclick="dl(${x.id})">تعطيل</button></td></tr>`).join('');
});
async function gen(){
  const r = await fetch('/api/admin/keys',{method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({count:+n.value,days:+d.value,plan:pl.value})});
  const x = await r.json(); if(r.ok){o.value=x.keys.join('\n'); setTimeout(()=>location.reload(),2500);}
}
async function bn(id,b){await fetch('/api/admin/users/'+id,{method:'PATCH',headers:{'Content-Type':'application/json'},body:JSON.stringify({banned:b})});location.reload();}
async function dl(id){await fetch('/api/admin/keys/'+id,{method:'DELETE'});location.reload();}
</script></body></html>
EOF

cat > public/ai.html <<'EOF'
<!DOCTYPE html><html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>AI</title>
<link rel="stylesheet" href="/css/style.css"></head><body><div class="wrap">
<nav><a href="/">الرئيسية</a><a href="/admin">أدمن</a><a href="/ai">AI</a></nav>
<h2 style="margin-bottom:14px">تحليل</h2>
<div class="card"><p class="muted">APK / libil2cpp.so / dump.cs</p>
<input type="file" id="f" style="margin-top:10px"><button class="btn" onclick="go()">حلّل</button>
<p class="muted" id="m" style="margin-top:10px"></p></div>
<div class="card"><table><thead><tr><th>#</th><th>ملف</th><th></th></tr></thead><tbody id="tb"></tbody></table></div>
<div class="card" id="o" hidden><pre id="j" style="white-space:pre-wrap;font-size:12px"></pre></div>
</div><script src="/js/app.js"></script><script>
guard('admin').then(async()=>{
  const d = await (await fetch('/api/ai/reports')).json();
  tb.innerHTML = d.reports.map(r=>`<tr><td>${r.id}</td><td>${r.name}</td>
    <td><a class="btn ghost" href="#" onclick="sh(${r.id});return false">فتح</a>
    <a class="btn ghost" href="/api/ai/reports/${r.id}/patch.py">patch.py</a></td></tr>`).join('');
});
async function go(){
  const fd = new FormData(); fd.append('file', f.files[0]); m.textContent='...';
  const r = await fetch('/api/ai/analyze',{method:'POST',body:fd}); const d = await r.json();
  if(!r.ok) return m.textContent=d.error; m.textContent='✅'; sh(d.id);
}
async function sh(id){
  const d = await (await fetch('/api/ai/reports/'+id)).json();
  o.hidden=false; j.textContent = JSON.stringify(JSON.parse(d.report.report_json),null,2);
}
</script></body></html>
EOF

# ── native ──
cat > native/il2cpp_resolver.h <<'EOF'
#pragma once
#include <dlfcn.h>
typedef void* (*t_dg)(); typedef void* (*t_cfn)(void*,const char*,const char*);
typedef void* (*t_mfn)(void*,const char*,int); typedef void* (*t_mp)(void*);
struct Il2Cpp {
  void* h=nullptr; t_dg dg{}; t_cfn cfn{}; t_mfn mfn{}; t_mp mp{};
  bool load(){ h=dlopen("libil2cpp.so",RTLD_LAZY); if(!h) return false;
    dg=(t_dg)dlsym(h,"il2cpp_domain_get"); cfn=(t_cfn)dlsym(h,"il2cpp_class_from_name");
    mfn=(t_mfn)dlsym(h,"il2cpp_class_get_method_from_name"); mp=(t_mp)dlsym(h,"il2cpp_method_get_pointer");
    return dg&&cfn&&mfn&&mp; }
  void* method(const char* ns,const char* c,const char* n,int a){
    void* k=cfn(nullptr,ns,c); if(!k) return nullptr;
    void* m=mfn(k,n,a); return m?mp(m):nullptr; }
};
inline Il2Cpp Il2Cpp;
EOF

cat > native/hooks.cpp <<'EOF'
#include "il2cpp_resolver.h"
#include <dobby.h>
struct V3{float x,y,z;};
static bool g_fly=false;
static void* pP=nullptr; static V3(*oP)(void*,V3)=nullptr;
static V3 hP(void* s,V3 p){ if(g_fly) p.y+=0.35f; return oP(s,p); }
static void* pG=nullptr; static V3(*oG)()=nullptr;
static V3 hG(){ if(g_fly) return {0,0,0}; return oG(); }
void install_hooks(){ if(!Il2Cpp.load()) return;
  pP=Il2Cpp.method("","Player","set_Position",1);
  if(pP) DobbyHook(pP,(void*)hP,(void**)&oP);
  pG=Il2Cpp.method("UnityEngine","Physics","get_gravity",0);
  if(pG) DobbyHook(pG,(void*)hG,(void**)&oG); }
void set_fly(bool v){g_fly=v;}
EOF

cat > native/esp.cpp <<'EOF'
#include <imgui.h>
#include <vector>
#include <algorithm>
#include <cstdio>
struct V3{float x,y,z;};
static bool g_e=false,g_r=false;
static bool w2s(const float*m,V3 w,float sw,float sh,ImVec2&o){
  float cx=m[0]*w.x+m[4]*w.y+m[8]*w.z+m[12], cy=m[1]*w.x+m[5]*w.y+m[9]*w.z+m[13],
        cw=m[3]*w.x+m[7]*w.y+m[11]*w.z+m[15];
  if(cw<0.01f) return false;
  o.x=(sw/2)*(1+cx/cw); o.y=(sh/2)*(1-cy/cw);
  return o.x>0&&o.y>0&&o.x<sw&&o.y<sh; }
void draw_esp(ImDrawList* d,const float*m,float sw,float sh,const std::vector<V3>&e){
  if(!g_e) return;
  for(auto&t:e){ ImVec2 s; if(!w2s(m,t,sw,sh,s)) continue;
    float h=900.f/std::max(1.f,t.z); ImU32 r=IM_COL32(255,40,40,235);
    d->AddRect({s.x-h*.22f,s.y-h},{s.x+h*.22f,s.y},r,2.f,0,2.f);
    d->AddLine({s.x-h*.28f,s.y},{s.x+h*.28f,s.y},r,1.5f);
    if(g_r){char b[24];snprintf(b,sizeof b,"%.0fm",t.z);d->AddText({s.x-12,s.y+4},r,b);} } }
void set_esp(bool v){g_e=v;} void set_reveal(bool v){g_r=v;}
EOF

cat > native/aimbot.cpp <<'EOF'
#include "il2cpp_resolver.h"
#include <cmath>
#include <vector>
struct V3{float x,y,z;};
static bool g_a=false; static float g_f=250.f;
static void* pR=nullptr; static void(*oR)(void*,V3)=nullptr;
static V3 sub(V3 a,V3 b){return{a.x-b.x,a.y-b.y,a.z-b.z};}
static float len(V3 v){return sqrtf(v.x*v.x+v.y*v.y+v.z*v.z);}
void aim_step(V3 me,const std::vector<V3>&t,V3 cam){
  if(!g_a||t.empty()) return;
  V3 b{}; float bd=1e9f;
  for(auto&x:t){ float d=len(sub(x,me)); if(d<bd&&d<g_f){bd=d;b=x;} }
  if(bd>g_f) return;
  V3 d=sub(b,cam);
  float yaw=atan2f(d.x,d.z)*57.2958f, pit=-atan2f(d.y,sqrtf(d.x*d.x+d.z*d.z))*57.2958f;
  if(pR) oR(nullptr,{pit,yaw,0}); }
void install_aimbot(){ pR=Il2Cpp.method("","Player","set_Rotation",1);
  if(pR) DobbyHook(pR,(void*)aim_step,(void**)&oR); }
void set_aim(bool v){g_a=v;} void set_fov(float v){g_f=v;}
EOF

cat > native/noclip.cpp <<'EOF'
#include "il2cpp_resolver.h"
static bool g_n=false;
static void* pR=nullptr; static float(*oR)(void*)=nullptr;
static float hR(void* s){ return g_n?0.01f:oR(s); }
void install_noclip(){ pR=Il2Cpp.method("UnityEngine","CharacterController","get_radius",0);
  if(pR) DobbyHook(pR,(void*)hR,(void**)&oR); }
void set_noclip(bool v){g_n=v;}
EOF

cat > native/menu.cpp <<'EOF'
#include <imgui.h>
extern void set_fly(bool); extern void set_esp(bool); extern void set_reveal(bool);
extern void set_aim(bool); extern void set_fov(float); extern void set_noclip(bool);
static bool g_o=true;
void draw_menu(){
  ImGui::SetNextWindowSize({240,0},ImGuiCond_Once);
  ImGui::Begin("FF MOD",&g_o,ImGuiWindowFlags_NoCollapse);
  static bool f,e,r,a,n; static float fv=250;
  if(ImGui::Checkbox("طيران",&f)) set_fly(f);
  if(ImGui::Checkbox("ESP",&e)) set_esp(e);
  if(ImGui::Checkbox("كشف أماكن",&r)) set_reveal(r);
  if(ImGui::Checkbox("Aimbot",&a)) set_aim(a);
  if(ImGui::SliderFloat("FOV",&fv,50,600)) set_fov(fv);
  if(ImGui::Checkbox("تجاوز الحواجز",&n)) set_noclip(n);
  ImGui::End(); }
EOF

cat > native/main.cpp <<'EOF'
#include <jni.h>
#include <android/log.h>
extern void install_hooks(); extern void install_aimbot(); extern void install_noclip(); extern void draw_menu();
__attribute__((constructor)) static void init(){
  install_hooks(); install_aimbot(); install_noclip();
  __android_log_print(ANDROID_LOG_INFO,"ffmod","loaded"); }
extern "C" JNIEXPORT void JNICALL Java_com_dts_freefireth_MainActivity_drawMenu(JNIEnv*,jobject){ draw_menu(); }
EOF

cat > native/CMakeLists.txt <<'EOF'
cmake_minimum_required(VERSION 3.20)
project(ffmod CXX)
set(CMAKE_CXX_STANDARD 17)
add_library(ffmod SHARED main.cpp hooks.cpp esp.cpp aimbot.cpp noclip.cpp menu.cpp)
target_link_libraries(ffmod log android EGL GLESv3 dl dobby imgui)
target_compile_options(ffmod PRIVATE -fvisibility=hidden -O2)
EOF

cat > native/ANTI_CHEAT.md <<'EOF'
| فحص | الباس |
|---|---|
| ptrace | Zygisk + Shamiko |
| /proc/self/maps | DenyList |
| frida | gadget مخفي / Dobby |
| magisk/su | Shamiko |
| checksum | patch verify |
| signature | نفس keystore |
EOF

cat > README.md <<'EOF'
# FF PANEL

بنل مفاتيح + تحليل AI + pipeline تحديثات.

## محلي
cp .env.example .env   # ← هنا كتحط ADMIN_PASS
npm install && npm start

## Docker
docker compose up -d --build

## الأدمن
`ADMIN_USER` / `ADMIN_PASS` من .env — كيتصنع أوتوماتيك فـ أول إقلاع إلا ما كاين حتى مستخدم.
EOF

echo "✅ ff-panel واجد"

# ════════════════════════════════════════════════════════
#                          ff-app
# ════════════════════════════════════════════════════════
cd ..
cd ff-app
mkdir -p app/src/main/java/com/ffpanel/manager app/src/main/res/layout \
         app/src/main/res/values app/src/main/res/drawable app/src/main/res/xml .github/workflows

cat > settings.gradle.kts <<'EOF'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
rootProject.name = "FFPanelManager"
include(":app")
EOF

cat > build.gradle.kts <<'EOF'
plugins {
    id("com.android.application") version "8.5.2" apply false
    id("org.jetbrains.kotlin.android") version "2.0.0" apply false
}
EOF

cat > gradle.properties <<'EOF'
org.gradle.jvmargs=-Xmx2g
android.useAndroidX=true
android.nonTransitiveRClass=true
EOF

cat > .gitignore <<'EOF'
.gradle/
build/
local.properties
.idea/
app/build/
EOF

cat > app/build.gradle.kts <<'EOF'
plugins { id("com.android.application"); id("org.jetbrains.kotlin.android") }

android {
    namespace = "com.ffpanel.manager"
    compileSdk = 34
    defaultConfig {
        applicationId = "com.ffpanel.manager"
        minSdk = 24
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
        buildConfigField("String", "BASE_URL", "\"${(project.findProperty("BASE_URL") as String?) ?: "https://"}\"")
    }
    buildFeatures { buildConfig = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}

dependencies {
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("androidx.work:work-runtime-ktx:2.9.1")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
}
EOF

cat > app/proguard-rules.pro <<'EOF'
-keep class com.ffpanel.manager.** { *; }
EOF

cat > app/src/main/AndroidManifest.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <application android:allowBackup="true" android:icon="@drawable/ic_launcher"
        android:label="@string/app_name" android:supportsRtl="true"
        android:theme="@style/Theme.AppCompat.DayNight.NoActionBar">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
        <provider android:name="androidx.core.content.FileProvider"
            android:authorities="${applicationId}.files" android:exported="false"
            android:grantUriPermissions="true">
            <meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/paths"/>
        </provider>
    </application>
</manifest>
EOF

cat > app/src/main/res/xml/paths.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<paths><files-path name="apk" path="."/></paths>
EOF

cat > app/src/main/res/values/strings.xml <<'EOF'
<resources><string name="app_name">FF Panel</string></resources>
EOF

cat > app/src/main/res/drawable/ic_launcher.xml <<'EOF'
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#080B0F" android:pathData="M0,0h108v108h-108z"/>
    <path android:fillColor="#00FF9D" android:pathData="M24,30h60v10h-48v14h38v10h-38v24h-12z"/>
</vector>
EOF

cat > app/src/main/res/layout/activity_main.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<ScrollView xmlns:android="http://schemas.android.com/apk/res/android"
    android:layout_width="match_parent" android:layout_height="match_parent"
    android:background="#080B0F">
  <LinearLayout android:layout_width="match_parent" android:layout_height="wrap_content"
      android:orientation="vertical" android:padding="22dp">
    <TextView android:layout_width="wrap_content" android:layout_height="wrap_content"
        android:text="FF PANEL" android:textColor="#00FF9D" android:textSize="26sp"
        android:textStyle="bold" android:paddingBottom="16dp"/>
    <EditText android:id="@+id/server" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:hint="رابط السيرفر"
        android:textColor="#D7E6F0" android:textColorHint="#6B8496" android:inputType="textUri"/>
    <EditText android:id="@+id/username" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:hint="الاسم"
        android:textColor="#D7E6F0" android:textColorHint="#6B8496"/>
    <EditText android:id="@+id/password" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:hint="كلمة السر"
        android:textColor="#D7E6F0" android:textColorHint="#6B8496" android:inputType="textPassword"/>
    <Button android:id="@+id/login" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:text="دخول"/>
    <EditText android:id="@+id/key" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:hint="FF-XXXX-XXXX-XXXX"
        android:textColor="#D7E6F0" android:textColorHint="#6B8496"/>
    <Button android:id="@+id/redeem" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:text="تفعيل"/>
    <Button android:id="@+id/update" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:text="تحميل آخر نسخة"/>
    <TextView android:id="@+id/hwid" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:paddingTop="14dp"
        android:textColor="#6B8496" android:textSize="12sp"/>
    <TextView android:id="@+id/status" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:paddingTop="14dp"
        android:textColor="#00FF9D" android:textSize="14sp"/>
  </LinearLayout>
</ScrollView>
EOF

cat > app/src/main/java/com/ffpanel/manager/Prefs.kt <<'EOF'
package com.ffpanel.manager

import android.content.Context
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl

class Prefs(ctx: Context) {
    private val p = ctx.getSharedPreferences("ffpanel", Context.MODE_PRIVATE)
    var server: String
        get() = p.getString("server", "") ?: ""
        set(v) = p.edit().putString("server", v.trimEnd('/')).apply()
    var lastVersion: String
        get() = p.getString("seen", "") ?: ""
        set(v) = p.edit().putString("seen", v).apply()
    val isLogged: Boolean get() = p.getBoolean("logged", false)
    fun setLogged(v: Boolean) = p.edit().putBoolean("logged", v).apply()
}

class PersistentCookies(ctx: Context) : CookieJar {
    private val p = ctx.getSharedPreferences("cookies", Context.MODE_PRIVATE)
    override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
        val cur = p.getString("c", "").orEmpty().split("\n").filter { it.isNotBlank() }.toMutableList()
        for (c in cookies) {
            cur.removeAll { it.startsWith(c.name + "=") }
            if (c.expiresAt > System.currentTimeMillis()) cur.add(c.toString())
        }
        p.edit().putString("c", cur.joinToString("\n")).apply()
    }
    override fun loadForRequest(url: HttpUrl): List<Cookie> =
        p.getString("c", "").orEmpty().split("\n").filter { it.isNotBlank() }
            .mapNotNull { Cookie.parse(url, it) }
}
EOF

cat > app/src/main/java/com/ffpanel/manager/Api.kt <<'EOF'
package com.ffpanel.manager

import android.content.Context
import android.provider.Settings
import okhttp3.*
import org.json.JSONObject
import java.io.File
import java.util.concurrent.TimeUnit

class Api(ctx: Context) {
    private val app = ctx.applicationContext
    val client: OkHttpClient = OkHttpClient.Builder()
        .cookieJar(PersistentCookies(app))
        .connectTimeout(20, TimeUnit.SECONDS).readTimeout(60, TimeUnit.SECONDS).build()

    fun hwid(): String =
        Settings.Secure.getString(app.contentResolver, Settings.Secure.ANDROID_ID) ?: "unknown"

    fun login(sv: String, u: String, p: String): Boolean {
        val r = Request.Builder().url("$sv/api/auth/login")
            .post(JSONObject().put("username", u).put("password", p).toString().toRequestBody(JSON))
            .build()
        client.newCall(r).execute().use { return it.isSuccessful }
    }

    fun redeem(sv: String, code: String): Pair<Boolean, String> {
        val r = Request.Builder().url("$sv/api/keys/redeem")
            .post(JSONObject().put("code", code).toString().toRequestBody(JSON)).build()
        client.newCall(r).execute().use {
            val m = runCatching { JSONObject(it.body?.string().orEmpty()).optString("error") }.getOrDefault("خطأ")
            return it.isSuccessful to m
        }
    }

    fun latest(sv: String): JSONObject? {
        val r = Request.Builder().url("$sv/api/updates/latest").build()
        client.newCall(r).execute().use {
            if (!it.isSuccessful) return null
            return JSONObject(it.body!!.string())
        }
    }

    fun download(url: String, dest: File, cb: (Int) -> Unit) {
        val r = Request.Builder().url(url).build()
        client.newCall(r).execute().use { res ->
            if (!res.isSuccessful) throw IllegalStateException("HTTP ${res.code}")
            val total = res.body!!.contentLength().coerceAtLeast(1L)
            res.body!!.byteStream().use { i ->
                dest.outputStream().use { o ->
                    val b = ByteArray(65536); var d = 0L
                    while (true) { val n = i.read(b); if (n <= 0) break
                        o.write(b, 0, n); d += n; cb(((d * 100) / total).toInt()) }
                }
            }
        }
    }

    companion object { val JSON: MediaType = "application/json".toMediaType() }
}
EOF

cat > app/src/main/java/com/ffpanel/manager/MainActivity.kt <<'EOF'
package com.ffpanel.manager

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.widget.Button
import android.widget.EditText
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.FileProvider
import kotlinx.coroutines.*
import java.io.File

class MainActivity : AppCompatActivity() {

    private lateinit var prefs: Prefs
    private lateinit var api: Api
    private lateinit var server: EditText
    private lateinit var user: EditText
    private lateinit var pass: EditText
    private lateinit var key: EditText
    private lateinit var status: TextView
    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())

    override fun onCreate(s: Bundle?) {
        super.onCreate(s)
        setContentView(R.layout.activity_main)

        prefs = Prefs(this)
        api = Api(this)
        server = findViewById(R.id.server)
        user = findViewById(R.id.username)
        pass = findViewById(R.id.password)
        key = findViewById(R.id.key)
        status = findViewById(R.id.status)

        server.setText(prefs.server.ifBlank { BuildConfig.BASE_URL })
        findViewById<TextView>(R.id.hwid).text = "HWID: " + api.hwid()

        findViewById<Button>(R.id.login).setOnClickListener { login() }
        findViewById<Button>(R.id.redeem).setOnClickListener { redeem() }
        findViewById<Button>(R.id.update).setOnClickListener { check() }

        askSources()
        UpdateWorker.schedule(this)
    }

    private fun login() = scope.launch {
        prefs.server = server.text.toString()
        if (prefs.server.length < 10) return@launch say("حط رابط")
        say("...")
        val ok = withContext(Dispatchers.IO) {
            runCatching { api.login(prefs.server, user.text.toString(), pass.text.toString()) }
                .getOrDefault(false)
        }
        prefs.setLogged(ok)
        say(if (ok) "✅" else "❌ بيانات غالطة")
    }

    private fun redeem() = scope.launch {
        val c = key.text.toString().trim().uppercase()
        if (c.isEmpty()) return@launch say("دخل المفتاح")
        val (ok, m) = withContext(Dispatchers.IO) { api.redeem(prefs.server, c) }
        say(if (ok) "✅ تفعّل" else "❌ $m")
    }

    private fun check() = scope.launch {
        say("كنشيك...")
        val i = withContext(Dispatchers.IO) { runCatching { api.latest(prefs.server) }.getOrNull() }
            ?: return@launch say("ما كاين تحديث")
        val v = i.optString("version", "?")
        val f = File(filesDir, "FFMod-$v.apk")
        try {
            withContext(Dispatchers.IO) { api.download(prefs.server + i.getString("url"), f) { p -> scope.launch { say("$p%") } } }
        } catch (e: Exception) { return@launch say("❌ فشل التحميل") }
        prefs.lastVersion = v
        val u = FileProvider.getUriForFile(this@MainActivity, "$packageName.files", f)
        val it = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(u, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        say("✅ ثبّتو")
        runCatching { startActivity(it) }.onFailure { say("❌ ما قدرتش") }
    }

    private fun askSources() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls())
            runCatching { startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))) }
    }

    private fun say(m: String) { status.text = m; Toast.makeText(this, m, Toast.LENGTH_SHORT).show() }

    override fun onDestroy() { super.onDestroy(); scope.cancel() }
}
EOF

cat > app/src/main/java/com/ffpanel/manager/UpdateWorker.kt <<'EOF'
package com.ffpanel.manager

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import androidx.core.app.NotificationCompat
import androidx.work.*
import java.util.concurrent.TimeUnit

class UpdateWorker(c: Context, p: WorkerParameters) : Worker(c, p) {
    override fun doWork(): Result {
        val pr = Prefs(applicationContext)
        if (!pr.isLogged) return Result.success()
        val i = runCatching { Api(applicationContext).latest(pr.server) }.getOrNull() ?: return Result.success()
        val v = i.optString("version", "")
        if (v.isEmpty() || v == pr.lastVersion) return Result.success()
        pr.lastVersion = v
        val nm = applicationContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.createNotificationChannel(NotificationChannel("upd", "تحديثات", NotificationManager.IMPORTANCE_HIGH))
        nm.notify(1, NotificationCompat.Builder(applicationContext, "upd")
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle("تحديث جديد: $v").setContentText("حل التطبيق").setAutoCancel(true).build())
        return Result.success()
    }
    companion object {
        fun schedule(c: Context) {
            WorkManager.getInstance(c).enqueueUniquePeriodicWork("upd", ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequestBuilder<UpdateWorker>(6, TimeUnit.HOURS).build())
        }
    }
}
EOF

cat > .github/workflows/build.yml <<'EOF'
name: Build APK
on:
  push: { branches: [main], tags: ["v*"] }
  workflow_dispatch:
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: "17" }
      - uses: gradle/actions/setup-gradle@v3
        with: { gradle-version: "8.7" }
      - run: gradle assembleDebug --no-daemon -PBASE_URL=${{ vars.BASE_URL || 'https://' }}
      - uses: actions/upload-artifact@v4
        with: { name: FF-Panel-APK, path: app/build/outputs/apk/debug/*.apk }
      - if: startsWith(github.ref, 'refs/tags/')
        uses: softprops/action-gh-release@v2
        with: { files: app/build/outputs/apk/debug/*.apk }
EOF

cat > set-url.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
URL="${1:?حط الرابط}"; URL="${URL%/}"
gh variable set BASE_URL --body "$URL"
git commit --allow-empty -qm "connect $URL" && git push -q
echo "✅ تربط بـ $URL — دير Actions → Build APK"
EOF
chmod +x set-url.sh

cat > README.md <<'EOF'
# FF Panel Manager

تطبيق أندرويد كيتصل بالبنل.

## البناء
Actions → Build APK → Run workflow → نزّل من Artifacts

## الربط
bash set-url.sh https://your-panel-url
EOF

cd ..
cat > link.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
PANEL="${1:-./ff-panel}"; APP="${2:-./ff-app}"
gh auth status >/dev/null 2>&1 || { echo "دير gh auth login"; exit 1; }
OWNER=$(gh api user -q .login)
push(){ cd "$1"; [ -d .git ] || git init -b main -q; git add -A; git commit -qm init || true
  gh repo create "$OWNER/$2" --public --source=. --remote=origin --push; cd - >/dev/null; }
push "$PANEL" ff-panel
push "$APP" ff-app
echo ""
echo "🔗 https://render.com/deploy?repo=https://github.com/$OWNER/ff-panel"
echo ""
echo "من بعد النشر: cd ff-app && bash set-url.sh https://<URL>"
EOF
chmod +x link.sh

echo ""
echo "✅✅ واجد كامل"
echo "▶ 1) cd ff-panel && cp .env.example .env   ← حط ADMIN_PASS"
echo "▶ 2) cd ff-panel && npm install && npm start"
echo "▶ 3) من جذر المجلد: bash link.sh"
