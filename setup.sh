#!/usr/bin/env bash
set -e

mkdir -p .github/workflows panel/store panel/data \
         app/src/main/java/com/zvix/app app/src/main/assets \
         app/src/main/res/values app/src/main/res/drawable gradle/wrapper

cat > .gitignore <<'ZVEOF'
.gradle/
build/
local.properties
.idea/
*.iml
panel/node_modules/
panel/data/
panel/.env
ZVEOF

cat > .github/workflows/build.yml <<'ZVEOF'
name: Build ZVIX APK
on:
  push:
  workflow_dispatch:
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'
      - uses: gradle/actions/setup-gradle@v4
        with:
          gradle-version: '8.7'
      - run: bash setup.sh
      - run: gradle assembleDebug --no-daemon
      - uses: actions/upload-artifact@v4
        with:
          name: ZVIX-apk
          path: app/build/outputs/apk/debug/*.apk
ZVEOF

cat > settings.gradle.kts <<'ZVEOF'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
rootProject.name = "ZVIX"
include(":app")
ZVEOF

cat > build.gradle.kts <<'ZVEOF'
plugins {
    id("com.android.application") version "8.5.2" apply false
    id("org.jetbrains.kotlin.android") version "1.9.24" apply false
}
ZVEOF

cat > gradle.properties <<'ZVEOF'
org.gradle.jvmargs=-Xmx2048m
android.useAndroidX=true
ZVEOF

cat > gradle/wrapper/gradle-wrapper.properties <<'ZVEOF'
distributionBase=GRADLE_USER_HOME
distributionPath=wrapper/dists
distributionUrl=https\://services.gradle.org/distributions/gradle-8.7-bin.zip
zipStoreBase=GRADLE_USER_HOME
zipStorePath=wrapper/dists
ZVEOF

cat > app/build.gradle.kts <<'ZVEOF'
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}
android {
    namespace = "com.zvix.app"
    compileSdk = 34
    defaultConfig {
        applicationId = "com.zvix.app"
        minSdk = 24
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
    }
    buildTypes { release { isMinifyEnabled = false } }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}
ZVEOF

cat > app/src/main/AndroidManifest.xml <<'ZVEOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.VIBRATE" />
    <application
        android:label="@string/app_name"
        android:icon="@drawable/logo"
        android:usesCleartextTraffic="true"
        android:hardwareAccelerated="true"
        android:theme="@style/Theme.ZVIX">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:configChanges="orientation|screenSize|keyboardHidden|uiMode">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
ZVEOF

cat > app/src/main/res/values/strings.xml <<'ZVEOF'
<resources><string name="app_name">ZVIX</string></resources>
ZVEOF

cat > app/src/main/res/values/themes.xml <<'ZVEOF'
<resources>
    <style name="Theme.ZVIX" parent="@android:style/Theme.Material.NoActionBar">
        <item name="android:windowBackground">#08080A</item>
        <item name="android:statusBarColor">#08080A</item>
        <item name="android:navigationBarColor">#08080A</item>
        <item name="android:windowLightStatusBar">false</item>
    </style>
</resources>
ZVEOF

cat > app/src/main/res/drawable/logo.xml <<'ZVEOF'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#0B0B0F" android:pathData="M0,0h108v108h-108z" />
    <group android:scaleX="4" android:scaleY="4" android:translateX="6" android:translateY="6">
        <path android:fillColor="#1B1B22" android:pathData="M12,3c3.6,0 6,2.4 6,5.6V15l1.6,3.2c0.4,0.8 -0.2,1.8 -1.1,1.8H5.5c-0.9,0 -1.5,-1 -1.1,-1.8L6,15V8.6C6,5.4 8.4,3 12,3Z" />
        <path android:fillColor="#E01020" android:pathData="M6.4,10.6h11.2l0.3,1.5H6.1z" />
        <path android:fillColor="#E01020" android:fillAlpha="0.8" android:pathData="M7.2,13.2h9.6l-1,1.6H8.2z" />
        <path android:fillColor="#2A2A33" android:pathData="M9,16.6h6l-0.6,1.6H9.6z" />
    </group>
</vector>
ZVEOF

cat > app/src/main/java/com/zvix/app/MainActivity.kt <<'ZVEOF'
package com.zvix.app

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.view.View
import android.webkit.JavascriptInterface
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.webkit.DownloadListener
import android.widget.FrameLayout
import android.widget.Toast
import java.security.MessageDigest

class MainActivity : Activity() {

    private lateinit var web: WebView
    private lateinit var browser: WebView
    private var browserOpen = false
    private var lastBack = 0L
    private var fileCb: ValueCallback<Array<Uri>>? = null

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.statusBarColor = 0xFF08080A.toInt()
        window.navigationBarColor = 0xFF08080A.toInt()

        val root = FrameLayout(this)
        root.setBackgroundColor(0xFF08080A.toInt())
        web = createWeb()
        browser = createWeb()
        root.addView(web, FrameLayout.LayoutParams(-1, -1))
        root.addView(browser, FrameLayout.LayoutParams(-1, -1))
        browser.visibility = View.GONE
        setContentView(root)

        web.addJavascriptInterface(Bridge(), "ZV")
        web.webChromeClient = object : WebChromeClient() {
            override fun onShowFileChooser(
                v: WebView?, cb: ValueCallback<Array<Uri>>?, p: FileChooserParams?
            ): Boolean {
                fileCb?.onReceiveValue(null)
                fileCb = cb
                val i = Intent(Intent.ACTION_GET_CONTENT)
                i.addCategory(Intent.CATEGORY_OPENABLE)
                i.type = "*/*"
                return try {
                    startActivityForResult(Intent.createChooser(i, "اختر ملف APK"), 7); true
                } catch (e: Exception) { fileCb = null; false }
            }
        }
        web.loadUrl("file:///android_asset/index.html")
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun createWeb(): WebView {
        val w = WebView(this)
        w.settings.javaScriptEnabled = true
        w.settings.domStorageEnabled = true
        w.settings.loadWithOverviewMode = true
        w.settings.useWideViewPort = true
        w.settings.setSupportZoom(false)
        if (Build.VERSION.SDK_INT >= 29) w.settings.forceDark = WebSettings.FORCE_DARK_ON
        w.setBackgroundColor(0xFF08080A.toInt())
        w.webViewClient = object : WebViewClient() {
            @Deprecated("Deprecated in Java")
            override fun shouldOverrideUrlLoading(view: WebView, url: String): Boolean {
                if (url.startsWith("http")) view.loadUrl(url)
                return true
            }
            override fun onPageFinished(view: WebView, url: String) {
                if (view === browser && browserOpen) injectBar(view)
            }
        }
        w.setDownloadListener(DownloadListener { url, _, _, _, _ ->
            try { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
            catch (e: Exception) { toastNow("تعذر فتح الرابط") }
        })
        return w
    }

    private fun injectBar(view: WebView) {
        val js = """
            (function(){
              if(document.getElementById('zvix-bar')) return;
              var d=document.createElement('div'); d.id='zvix-bar';
              d.style.cssText='position:fixed;left:10px;right:10px;bottom:16px;z-index:2147483647;display:flex;gap:8px;align-items:center;background:rgba(10,10,13,.94);border:1px solid rgba(224,16,32,.45);border-radius:16px;padding:8px;box-shadow:0 12px 34px rgba(0,0,0,.55);direction:rtl;font-family:sans-serif';
              var b='flex:1;padding:11px;border-radius:11px;border:none;background:rgba(255,255,255,.08);color:#fff;font-size:13px;font-weight:bold';
              d.innerHTML='<button id="zvix-back" style="'+b+'">رجوع</button><button id="zvix-re" style="'+b+'">تحديث</button><button id="zvix-x" style="'+b+';background:#e01020;flex:0 0 52px">×</button>';
              document.body.appendChild(d);
              document.getElementById('zvix-back').onclick=function(){ ZV.browserBack(); };
              document.getElementById('zvix-re').onclick=function(){ ZV.browserReload(); };
              document.getElementById('zvix-x').onclick=function(){ ZV.closeBrowser(); };
            })();
        """.trimIndent()
        view.evaluateJavascript(js, null)
    }

    private fun toastNow(m: String) = runOnUiThread { Toast.makeText(this, m, Toast.LENGTH_SHORT).show() }

    inner class Bridge {
        @JavascriptInterface
        fun vibrate(ms: Int) {
            val v = getSystemService(VIBRATOR_SERVICE) as Vibrator
            if (Build.VERSION.SDK_INT >= 26)
                v.vibrate(VibrationEffect.createOneShot(ms.toLong(), VibrationEffect.DEFAULT_AMPLITUDE))
            else @Suppress("DEPRECATION") v.vibrate(ms.toLong())
        }
        @JavascriptInterface fun toast(m: String) = toastNow(m)
        @JavascriptInterface fun hwid(): String {
            val id = Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: "nodevice"
            val d = MessageDigest.getInstance("SHA-256").digest((id + packageName).toByteArray())
            return d.joinToString("") { "%02x".format(it) }.take(24).uppercase()
        }
        @JavascriptInterface fun appVersion(): String = "1.0"
        @JavascriptInterface fun openUrl(u: String) = runOnUiThread {
            browserOpen = true; browser.visibility = View.VISIBLE; browser.loadUrl(u)
        }
        @JavascriptInterface fun openExternal(u: String) = runOnUiThread {
            try { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u))) }
            catch (e: Exception) { toastNow("تعذر فتح الرابط") }
        }
        @JavascriptInterface fun browserBack() = runOnUiThread {
            if (browser.canGoBack()) browser.goBack() else closeBrowserNow()
        }
        @JavascriptInterface fun browserReload() = runOnUiThread { browser.reload() }
        @JavascriptInterface fun closeBrowser() = runOnUiThread { closeBrowserNow() }
        @JavascriptInterface fun exit() = runOnUiThread { finish() }
    }

    private fun closeBrowserNow() {
        browserOpen = false
        browser.visibility = View.GONE
        browser.loadUrl("about:blank")
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(req: Int, code: Int, data: Intent?) {
        if (req == 7) {
            fileCb?.onReceiveValue(if (code == RESULT_OK && data?.data != null) arrayOf(data.data!!) else null)
            fileCb = null
            return
        }
        super.onActivityResult(req, code, data)
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (browserOpen) {
            if (browser.canGoBack()) browser.goBack() else closeBrowserNow()
            return
        }
        if (web.canGoBack()) { web.goBack(); return }
        val now = System.currentTimeMillis()
        if (now - lastBack < 2000) finish() else { lastBack = now; toastNow("اضغط رجوع مرة أخرى للخروج") }
    }
}
ZVEOF

cat > panel/package.json <<'ZVEOF'
{
  "name": "zvix-panel",
  "version": "1.0.0",
  "private": true,
  "type": "module",
  "engines": { "node": ">=20" },
  "scripts": { "start": "node server.js" },
  "dependencies": {
    "express": "^4.19.2",
    "multer": "^1.4.5-lts.1"
  }
}
ZVEOF

cat > panel/.env.example <<'ZVEOF'
PORT=3000
DB_FILE=./data/db.json
ADMIN_TOKEN=بدلها-بكلمة-سر-طويلة
VENICE_API_KEY=
VENICE_MODEL=deepseek-v4-1-flash-uncensored
APP_VERSION=1.0
ZVEOF

cat > panel/server.js <<'ZVEOF'
import express from 'express';
import multer from 'multer';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const PORT = Number(process.env.PORT || 3000);
const DB_FILE = process.env.DB_FILE || './data/db.json';
const ADMIN = process.env.ADMIN_TOKEN || 'change-me';
const VKEY = process.env.VENICE_API_KEY || '';
const VMODEL = process.env.VENICE_MODEL || 'deepseek-v4-1-flash-uncensored';
const VER = process.env.APP_VERSION || '1.0';

fs.mkdirSync(path.dirname(DB_FILE), { recursive: true });
fs.mkdirSync('./data/tmp', { recursive: true });
const db = fs.existsSync(DB_FILE)
  ? JSON.parse(fs.readFileSync(DB_FILE, 'utf8'))
  : { keys: [], logs: [], versions: [] };
db.keys ??= []; db.logs ??= []; db.versions ??= [];
const save = () => fs.writeFileSync(DB_FILE, JSON.stringify(db, null, 2));
const log = (a, ip) => {
  db.logs.push({ a, ip, at: new Date().toISOString() });
  if (db.logs.length > 2000) db.logs.splice(0, 500);
  save();
};

const app = express();
app.set('trust proxy', 1);
app.use(express.json({ limit: '1mb' }));
app.use((req, res, next) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, x-admin');
  res.setHeader('Access-Control-Allow-Methods', 'GET,POST,DELETE,OPTIONS');
  if (req.method === 'OPTIONS') return res.sendStatus(204);
  next();
});
const up = multer({ dest: './data/tmp', limits: { fileSize: 400 * 1024 * 1024 } });
const admin = (req, res, next) =>
  req.get('x-admin') === ADMIN ? next() : res.status(403).json({ error: 'forbidden' });

app.get('/api/health', (_, res) => res.json({ ok: true, version: VER }));

app.post('/api/client/validate', (req, res) => {
  const key = String(req.body?.key || '').trim().toUpperCase();
  const hwid = String(req.body?.hwid || '').trim();
  if (!key || !hwid) return res.json({ valid: false, reason: 'missing' });
  const k = db.keys.find(x => x.code === key);
  if (!k || !k.active) return res.json({ valid: false, reason: 'invalid' });
  if (k.expires_at && new Date(k.expires_at) < new Date())
    return res.json({ valid: false, reason: 'expired' });
  if (!k.hwid) { k.hwid = hwid; save(); }
  else if (k.hwid !== hwid) return res.json({ valid: false, reason: 'hwid' });
  log('auth:' + key, req.ip);
  res.json({ valid: true, plan: k.plan, expires_at: k.expires_at });
});

app.get('/api/updates/check', (req, res) => {
  const v = db.versions.filter(x => x.ready).at(-1);
  res.json({ update: !!v && v.version !== String(req.query.version || ''), latest: v?.version || null });
});

app.get('/api/updates/latest', (_, res) => {
  const v = db.versions.filter(x => x.ready).at(-1);
  if (!v) return res.status(404).json({ error: 'none' });
  res.json(v);
});

app.post('/api/admin/keys', admin, (req, res) => {
  const n = Math.min(Number(req.body?.count) || 1, 100);
  const days = Number(req.body?.days) || 30;
  const plan = String(req.body?.plan || 'basic');
  const exp = new Date(Date.now() + days * 864e5).toISOString();
  const out = [];
  for (let i = 0; i < n; i++) {
    const code = 'ZVIX-' + crypto.randomBytes(4).toString('hex').toUpperCase();
    db.keys.push({ code, plan, active: true, hwid: null, expires_at: exp, created_at: new Date().toISOString() });
    out.push(code);
  }
  save();
  res.json({ ok: true, keys: out });
});

app.get('/api/admin/keys', admin, (_, res) => res.json({ keys: db.keys }));
app.get('/api/admin/logs', admin, (_, res) => res.json({ logs: db.logs.slice(-200) }));
app.delete('/api/admin/keys/:code', admin, (req, res) => {
  const k = db.keys.find(x => x.code === req.params.code);
  if (k) k.active = false;
  save();
  res.json({ ok: true });
});

app.post('/api/admin/version', admin, (req, res) => {
  const v = String(req.body?.version || '');
  const url = String(req.body?.url || '');
  if (!v || !url) return res.status(400).json({ error: 'version + url' });
  db.versions.push({ version: v, url, ready: true, created_at: new Date().toISOString() });
  save();
  res.json({ ok: true });
});

app.post('/api/ai/analyze', up.single('file'), async (req, res) => {
  if (!req.file) return res.status(400).json({ error: 'no file' });
  try {
    const buf = fs.readFileSync(req.file.path);
    const sha = crypto.createHash('sha256').update(buf).digest('hex');
    const raw = buf.toString('latin1');
    const arch = ['arm64-v8a', 'armeabi-v7a', 'x86_64'].filter(a => raw.includes('lib/' + a));
    const strings = raw.match(/[ -~]{6,80}/g) || [];
    const sample = [...new Set(strings)].slice(0, 4000).join('\n').slice(0, 60000);
    const report = await analyze(sample, { sha, arch, size: buf.length });
    res.json({ sha256: sha, arch, size: buf.length, report });
  } catch (e) {
    console.error(e);
    res.status(500).json({ error: 'analyze failed' });
  } finally {
    fs.unlink(req.file.path, () => {});
  }
});

async function analyze(sample, meta) {
  if (!VKEY) return { note: 'VENICE_API_KEY غير مضبوط', meta };
  const r = await fetch('https://api.venice.ai/api/v1/chat/completions', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + VKEY },
    body: JSON.stringify({
      model: VMODEL,
      temperature: 0.2,
      messages: [
        { role: 'system', content: 'أنت مهندس Reverse Engineering على Unity IL2CPP. أعطِ JSON صافي فقط بدون شرح.' },
        { role: 'user', content: `بيانات الملف: ${JSON.stringify(meta)}\n\nمقتطف strings:\n${sample}\n\nأعطني JSON بمفاتيح: engine{unity_version,il2cpp,arch[]}, anti_cheat[], features{fly,esp,aimbot,unlock} وكل rva=null إذا ما فيه دليل.` }
      ]
    })
  });
  const j = await r.json();
  const txt = j?.choices?.[0]?.message?.content || '';
  try { return JSON.parse(txt.replace(/```json|```/g, '').trim()); }
  catch { return { raw: txt, meta }; }
}

app.listen(PORT, () => console.log('ZVIX panel on :' + PORT));
ZVEOF

cat > panel/README.md <<'ZVEOF'
# ZVIX panel
npm install
cp .env.example .env   # عدّل ADMIN_TOKEN
npm start

توليد مفتاح:
curl -X POST http://localhost:3000/api/admin/keys \
  -H "x-admin: ADMIN_TOKEN" -H "Content-Type: application/json" \
  -d '{"count":5,"days":30,"plan":"pro"}'
ZVEOF

echo "OK"
