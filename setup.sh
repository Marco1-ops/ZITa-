#!/usr/bin/env bash
set -e

mkdir -p .github app/src/main/java/com/zvix/app app/src/main/assets \
         app/src/main/res/values app/src/main/res/drawable gradle/wrapper

cat > .gitignore <<'ZVEOF'
.gradle/
build/
local.properties
.idea/
*.iml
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
kotlin.code.style=official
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
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path android:fillColor="#0B0B0F" android:pathData="M0,0h108v108h-108z" />
    <group android:scaleX="4" android:scaleY="4" android:translateX="6" android:translateY="6">
        <path
            android:fillColor="#1B1B22"
            android:pathData="M12,3c3.6,0 6,2.4 6,5.6V15l1.6,3.2c0.4,0.8 -0.2,1.8 -1.1,1.8H5.5c-0.9,0 -1.5,-1 -1.1,-1.8L6,15V8.6C6,5.4 8.4,3 12,3Z" />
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
import android.view.View
import android.webkit.JavascriptInterface
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.webkit.DownloadListener
import android.widget.FrameLayout
import android.widget.Toast

class MainActivity : Activity() {

    private lateinit var web: WebView
    private lateinit var browser: WebView
    private var browserOpen = false
    private var lastBack = 0L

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
              var d=document.createElement('div');
              d.id='zvix-bar';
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
        @JavascriptInterface fun appVersion(): String = "1.0"
    }

    private fun closeBrowserNow() {
        browserOpen = false
        browser.visibility = View.GONE
        browser.loadUrl("about:blank")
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

cat > app/src/main/assets/index.html <<'ZVEOF'
<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>ZVIX</title>
<link href="https://fonts.googleapis.com/css2?family=Tajawal:wght@400;500;700;800&display=swap" rel="stylesheet">
<style>
:root{--accent:#e01020;--bg:#08080a;--card:rgba(255,255,255,.045);--line:rgba(255,255,255,.09);--txt:#fff;--mut:#8a8a95;--r:16px;--fs:1}
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
html,body{margin:0;height:100%}
body{background:var(--bg);color:var(--txt);font-family:'Tajawal',system-ui,sans-serif;font-size:calc(15px * var(--fs));overflow:hidden;user-select:none}
body::before{content:"";position:fixed;inset:0;pointer-events:none;
  background:radial-gradient(120% 60% at 85% -12%,color-mix(in srgb,var(--accent) 26%,transparent),transparent 62%),
             radial-gradient(90% 55% at 5% 112%,color-mix(in srgb,var(--accent) 12%,transparent),transparent 62%)}
.logo{width:100%;height:100%;display:block}
#splash{position:fixed;inset:0;z-index:99;background:#08080a;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:16px;transition:opacity .45s,visibility .45s}
#splash.gone{opacity:0;visibility:hidden}
#splash .box{width:118px;height:118px;border-radius:28px;overflow:hidden;border:1px solid rgba(224,16,32,.5);background:#0d0d12;animation:pop .9s cubic-bezier(.2,1.2,.3,1) both;box-shadow:0 0 60px rgba(224,16,32,.35)}
#splash h1{margin:0;font-size:26px;letter-spacing:8px;font-weight:800}
#splash p{margin:0;color:var(--mut);font-size:12px;letter-spacing:2px}
#splash .bar{width:130px;height:3px;border-radius:9px;background:rgba(255,255,255,.1);overflow:hidden}
#splash .bar i{display:block;height:100%;width:5%;background:var(--accent);animation:load 1.5s ease forwards}
@keyframes pop{from{opacity:0;transform:scale(.7)}to{opacity:1;transform:scale(1)}}
@keyframes load{to{width:100%}}
header{display:flex;align-items:center;gap:10px;padding:16px 16px 10px}
header .box{width:42px;height:42px;border-radius:13px;overflow:hidden;border:1px solid rgba(224,16,32,.5);background:#0d0d12;flex:0 0 auto}
header .t{flex:1}
header .t b{display:block;font-size:17px;letter-spacing:.5px}
header .t span{font-size:11px;color:var(--mut)}
.pill{font-size:11px;color:color-mix(in srgb,var(--accent) 65%,#fff);background:color-mix(in srgb,var(--accent) 16%,transparent);border:1px solid color-mix(in srgb,var(--accent) 35%,transparent);padding:5px 10px;border-radius:99px}
main{height:calc(100% - 132px);overflow-y:auto;padding:4px 16px 24px;scrollbar-width:none}
main::-webkit-scrollbar{display:none}
.page{display:none;animation:fade .25s ease}
.page.on{display:block}
@keyframes fade{from{opacity:0;transform:translateY(6px)}to{opacity:1;transform:none}}
.hero{border-radius:20px;padding:16px;margin-bottom:14px;background:linear-gradient(135deg,color-mix(in srgb,var(--accent) 22%,transparent),rgba(20,20,26,.6));border:1px solid color-mix(in srgb,var(--accent) 30%,transparent)}
.hero b{display:block;font-size:15px;margin-bottom:6px}
.hero p{margin:0;font-size:12px;line-height:1.75;color:#b7b7c2}
.hero .row{display:flex;gap:8px;margin-top:12px}
.btn{border:none;font-family:inherit;font-size:13px;font-weight:700;border-radius:12px;padding:12px 14px;color:#fff;background:var(--accent);cursor:pointer;transition:transform .12s}
.btn:active{transform:scale(.96)}
.btn.ghost{background:rgba(255,255,255,.07);border:1px solid var(--line);color:var(--txt)}
.lbl{font-size:11px;color:var(--mut);margin:0 2px 9px}
.grid{display:grid;grid-template-columns:1fr 1fr;gap:10px}
.tile{background:var(--card);border:1px solid var(--line);border-radius:var(--r);padding:13px;cursor:pointer;transition:transform .14s,border-color .2s}
.tile:active{transform:scale(.965);border-color:color-mix(in srgb,var(--accent) 55%,transparent)}
.tile .ic{width:30px;height:30px;border-radius:10px;display:grid;place-items:center;margin-bottom:9px;background:color-mix(in srgb,var(--accent) 18%,transparent);color:color-mix(in srgb,var(--accent) 60%,#fff)}
.tile .ic svg{width:16px;height:16px;fill:none;stroke:currentColor;stroke-width:1.9;stroke-linecap:round;stroke-linejoin:round}
.tile b{display:block;font-size:13px}
.tile span{font-size:11px;color:#84848f}
.card{background:var(--card);border:1px solid var(--line);border-radius:var(--r);padding:14px;margin-bottom:12px}
.card h3{margin:0 0 10px;font-size:13px;font-weight:700}
textarea{width:100%;background:rgba(0,0,0,.35);border:1px solid var(--line);border-radius:11px;padding:11px;color:var(--txt);font-family:inherit;font-size:13px;outline:none;user-select:text;resize:none;min-height:90px;line-height:1.7}
textarea:focus{border-color:color-mix(in srgb,var(--accent) 55%,transparent)}
input[type=range]{width:100%;accent-color:var(--accent)}
.chk{display:flex;align-items:center;gap:8px;font-size:12px;color:#c3c3cd;margin:7px 0}
.chk input{accent-color:var(--accent);width:16px;height:16px}
.out{background:rgba(0,0,0,.4);border:1px dashed var(--line);border-radius:11px;padding:12px;font-family:ui-monospace,monospace;font-size:13px;word-break:break-all;min-height:44px;display:flex;align-items:center;justify-content:center;text-align:center;user-select:text}
.meta{display:flex;gap:8px;margin-top:10px;flex-wrap:wrap}
.meta div{flex:1;background:rgba(255,255,255,.04);border-radius:10px;padding:9px;text-align:center;font-size:11px;color:var(--mut)}
.meta div b{display:block;font-size:16px;color:var(--txt);margin-bottom:2px}
#clock{font-size:44px;font-weight:800;text-align:center;letter-spacing:2px;margin:6px 0 12px;font-variant-numeric:tabular-nums}
.swatches{display:flex;gap:9px;flex-wrap:wrap}
.sw{width:34px;height:34px;border-radius:11px;border:2px solid transparent;cursor:pointer}
.sw.on{border-color:#fff}
nav{position:fixed;bottom:0;left:0;right:0;display:flex;justify-content:space-around;padding:10px 8px calc(12px + env(safe-area-inset-bottom));border-top:1px solid rgba(255,255,255,.07);background:rgba(10,10,13,.92);backdrop-filter:blur(14px)}
nav a{flex:1;text-align:center;font-size:10px;color:#6e6e79;text-decoration:none;padding:4px 0;transition:color .2s}
nav a svg{display:block;margin:0 auto 3px;width:19px;height:19px;fill:none;stroke:currentColor;stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round}
nav a.on{color:var(--accent)}
</style>
</head>
<body>

<div id="splash">
  <div class="box">
    <svg class="logo" viewBox="0 0 24 24"><path d="M12 3c3.6 0 6 2.4 6 5.6V15l1.6 3.2c.4.8-.2 1.8-1.1 1.8H5.5c-.9 0-1.5-1-1.1-1.8L6 15V8.6C6 5.4 8.4 3 12 3Z" fill="#1b1b22"/><path d="M6.4 10.6h11.2l.3 1.5H6.1z" fill="#e01020"/><path d="M7.2 13.2h9.6l-1 1.6H8.2z" fill="#e01020" opacity=".8"/><path d="M9 16.6h6l-.6 1.6H9.6z" fill="#2a2a33"/></svg>
  </div>
  <h1>ZVIX</h1><p>نسخة النينجا</p>
  <div class="bar"><i></i></div>
</div>

<header>
  <div class="box">
    <svg class="logo" viewBox="0 0 24 24"><path d="M12 3c3.6 0 6 2.4 6 5.6V15l1.6 3.2c.4.8-.2 1.8-1.1 1.8H5.5c-.9 0-1.5-1-1.1-1.8L6 15V8.6C6 5.4 8.4 3 12 3Z" fill="#1b1b22"/><path d="M6.4 10.6h11.2l.3 1.5H6.1z" fill="#e01020"/><path d="M7.2 13.2h9.6l-1 1.6H8.2z" fill="#e01020" opacity=".8"/><path d="M9 16.6h6l-.6 1.6H9.6z" fill="#2a2a33"/></svg>
  </div>
  <div class="t"><b>ZVIX</b><span>نسخة النينجا · v1.0</span></div>
  <div class="pill">جاهز</div>
</header>

<main>
  <section class="page on" id="p-home">
    <div class="hero">
      <b>أهلاً بك في ZVIX</b>
      <p>كل أدواتك في مكان واحد — متصفح سريع، مولّد كلمات سر، وأدوات نصية، بثيم نينجا أحمر.</p>
      <div class="row">
        <button class="btn" onclick="go('tools')">ابدأ الآن</button>
        <button class="btn ghost" onclick="go('about')">عن التطبيق</button>
      </div>
    </div>
    <p class="lbl">الأدوات</p>
    <div class="grid">
      <div class="tile" onclick="askUrl()">
        <div class="ic"><svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.5 2.6 2.5 15.4 0 18M12 3c-2.5 2.6-2.5 15.4 0 18"/></svg></div>
        <b>متصفح ZVIX</b><span>تصفح بسرعة</span>
      </div>
      <div class="tile" onclick="go('tools')">
        <div class="ic"><svg viewBox="0 0 24 24"><circle cx="8" cy="15" r="4"/><path d="M11 12l8-8 3 3-2 2-2-2"/></svg></div>
        <b>كلمات السر</b><span>توليد قوي</span>
      </div>
      <div class="tile" onclick="go('tools')">
        <div class="ic"><svg viewBox="0 0 24 24"><path d="M5 6h14M5 12h9M5 18h12"/></svg></div>
        <b>أدوات نصية</b><span>عدّاد وترميز</span>
      </div>
      <div class="tile" onclick="go('tools')">
        <div class="ic"><svg viewBox="0 0 24 24"><circle cx="12" cy="13" r="8"/><path d="M12 9v4l3 2M9 3h6"/></svg></div>
        <b>مؤقت التركيز</b><span>عدّاد تنازلي</span>
      </div>
      <div class="tile" onclick="go('settings')">
        <div class="ic"><svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2M7 17l-2 2"/></svg></div>
        <b>الإعدادات</b><span>الثيم والمظهر</span>
      </div>
      <div class="tile" onclick="go('about')">
        <div class="ic"><svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 8h.01"/></svg></div>
        <b>عن التطبيق</b><span>معلومات</span>
      </div>
    </div>
  </section>

  <section class="page" id="p-tools">
    <div class="card">
      <h3>مولّد كلمات السر</h3>
      <div class="out" id="pwOut">— اضغط توليد —</div>
      <div style="margin-top:10px;font-size:12px;color:var(--mut)">الطول: <b id="lenV" style="color:var(--txt)">16</b></div>
      <input type="range" id="len" min="8" max="40" value="16" oninput="lenV.textContent=this.value">
      <label class="chk"><input type="checkbox" id="oL" checked> حروف صغيرة</label>
      <label class="chk"><input type="checkbox" id="oU" checked> حروف كبيرة</label>
      <label class="chk"><input type="checkbox" id="oN" checked> أرقام</label>
      <label class="chk"><input type="checkbox" id="oS"> رموز</label>
      <div class="meta">
        <div><button class="btn" style="width:100%" onclick="genPw()">توليد</button></div>
        <div><button class="btn ghost" style="width:100%" onclick="copyEl('pwOut')">نسخ</button></div>
      </div>
    </div>

    <div class="card">
      <h3>أدوات نصية</h3>
      <textarea id="txt" placeholder="اكتب أو الصق النص هنا..." oninput="count()"></textarea>
      <div class="meta">
        <div><b id="cW">0</b>كلمات</div><div><b id="cC">0</b>حروف</div><div><b id="cL">0</b>أسطر</div>
      </div>
      <div class="meta">
        <div><button class="btn ghost" style="width:100%" onclick="toCase('u')">كبير</button></div>
        <div><button class="btn ghost" style="width:100%" onclick="toCase('l')">صغير</button></div>
        <div><button class="btn ghost" style="width:100%" onclick="b64(1)">ترميز</button></div>
        <div><button class="btn ghost" style="width:100%" onclick="b64(0)">فك ترميز</button></div>
      </div>
    </div>

    <div class="card">
      <h3>مؤقت التركيز</h3>
      <div id="clock">25:00</div>
      <div class="meta">
        <div><button class="btn" style="width:100%" id="tBtn" onclick="toggleTimer()">تشغيل</button></div>
        <div><button class="btn ghost" style="width:100%" onclick="resetTimer()">تصفير</button></div>
      </div>
    </div>
  </section>

  <section class="page" id="p-settings">
    <div class="card"><h3>لون الثيم</h3><div class="swatches" id="sw"></div></div>
    <div class="card">
      <h3>السلوك</h3>
      <label class="chk"><input type="checkbox" id="sHap" checked onchange="save()"> اهتزاز عند الضغط</label>
      <label class="chk"><input type="checkbox" id="sAnim" checked onchange="save()"> حركات واجهة</label>
      <div style="margin-top:12px;font-size:12px;color:var(--mut)">حجم الخط: <b id="fsV" style="color:var(--txt)">100%</b></div>
      <input type="range" id="fs" min="85" max="125" value="100" oninput="setFs(this.value)">
    </div>
    <div class="card"><h3>بيانات</h3>
      <button class="btn ghost" style="width:100%" onclick="wipe()">تصفير كل الإعدادات</button>
    </div>
  </section>

  <section class="page" id="p-about">
    <div class="card" style="text-align:center">
      <div style="width:96px;height:96px;border-radius:24px;overflow:hidden;border:1px solid rgba(224,16,32,.5);margin:0 auto 12px;background:#0d0d12">
        <svg class="logo" viewBox="0 0 24 24"><path d="M12 3c3.6 0 6 2.4 6 5.6V15l1.6 3.2c.4.8-.2 1.8-1.1 1.8H5.5c-.9 0-1.5-1-1.1-1.8L6 15V8.6C6 5.4 8.4 3 12 3Z" fill="#1b1b22"/><path d="M6.4 10.6h11.2l.3 1.5H6.1z" fill="#e01020"/><path d="M7.2 13.2h9.6l-1 1.6H8.2z" fill="#e01020" opacity=".8"/><path d="M9 16.6h6l-.6 1.6H9.6z" fill="#2a2a33"/></svg>
      </div>
      <h3 style="font-size:18px;letter-spacing:4px">ZVIX</h3>
      <p style="font-size:12px;color:var(--mut);line-height:1.8;margin:0">
        تطبيق أدوات خفيف بثيم نينجا. الإصدار 1.0<br>يعمل بالكامل على جهازك، بدون حسابات ولا سيرفرات.
      </p>
    </div>
    <div class="card"><h3>معلومات</h3>
      <div style="font-size:12px;color:var(--mut);line-height:2">
        الإصدار: <span style="color:var(--txt)">1.0</span><br>
        الحزمة: <span style="color:var(--txt)">com.zvix.app</span><br>
        المحرّك: <span style="color:var(--txt)">WebView</span>
      </div>
    </div>
    <button class="btn ghost" style="width:100%;margin-bottom:20px" onclick="ZV.exit()">إغلاق التطبيق</button>
  </section>
</main>

<nav>
  <a href="#" class="on" data-p="home" onclick="go('home');return false">
    <svg viewBox="0 0 24 24"><path d="M3 10l9-7 9 7v10a1 1 0 01-1 1h-5v-6H9v6H4a1 1 0 01-1-1z"/></svg>الرئيسية</a>
  <a href="#" data-p="tools" onclick="go('tools');return false">
    <svg viewBox="0 0 24 24"><path d="M14 6l4 4M4 20l6-6M13 4l7 7-9 9H4v-7z"/></svg>الأدوات</a>
  <a href="#" data-p="settings" onclick="go('settings');return false">
    <svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2M7 17l-2 2"/></svg>الإعدادات</a>
  <a href="#" data-p="about" onclick="go('about');return false">
    <svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 8h.01"/></svg>حول</a>
</nav>

<script>
const ACCENTS=['#e01020','#ff3b30','#00c2a8','#3b82f6','#a855f7','#f59e0b'];
const S={accent:'#e01020',hap:true,anim:true,fs:100};
function buzz(ms){ if(S.hap && window.ZV) try{ZV.vibrate(ms)}catch(e){} }
function go(p){
  document.querySelectorAll('.page').forEach(x=>x.classList.remove('on'));
  document.getElementById('p-'+p).classList.add('on');
  document.querySelectorAll('nav a').forEach(a=>a.classList.toggle('on',a.dataset.p===p));
  document.querySelector('main').scrollTop=0; buzz(8);
}
function apply(){
  document.documentElement.style.setProperty('--accent',S.accent);
  document.documentElement.style.setProperty('--fs',(S.fs/100).toFixed(2));
  sHap.checked=S.hap; sAnim.checked=S.anim; fs.value=S.fs; fsV.textContent=S.fs+'%';
  document.querySelectorAll('.sw').forEach(x=>x.classList.toggle('on',x.dataset.c===S.accent));
}
function save(){
  S.hap=sHap.checked; S.anim=sAnim.checked;
  localStorage.zvix=JSON.stringify(S); apply();
}
function setFs(v){ S.fs=+v; localStorage.zvix=JSON.stringify(S); apply(); }
function wipe(){ localStorage.removeItem('zvix'); location.reload(); }
(function init(){
  try{ Object.assign(S, JSON.parse(localStorage.zvix||'{}')); }catch(e){}
  ACCENTS.forEach(c=>{
    const d=document.createElement('div');
    d.className='sw'; d.dataset.c=c; d.style.background=c;
    d.onclick=()=>{ S.accent=c; localStorage.zvix=JSON.stringify(S); apply(); buzz(10); };
    sw.appendChild(d);
  });
  apply();
  setTimeout(()=>document.getElementById('splash').classList.add('gone'),1700);
})();
function askUrl(){
  buzz(10);
  const u=prompt('عنوان الموقع (مثال: venice.ai)','');
  if(!u) return;
  let url=u.trim(); if(!/^https?:\/\//i.test(url)) url='https://'+url;
  try{ ZV.openUrl(url); }catch(e){ location.href=url; }
}
function genPw(){
  const pools=[];
  if(oL.checked) pools.push('abcdefghijkmnopqrstuvwxyz');
  if(oU.checked) pools.push('ABCDEFGHJKLMNPQRSTUVWXYZ');
  if(oN.checked) pools.push('23456789');
  if(oS.checked) pools.push('!@#$%^&*-_=+?');
  if(!pools.length){ toastMsg('اختر نوع واحد على الأقل'); return; }
  const all=pools.join(''), n=+len.value;
  const buf=new Uint32Array(n); crypto.getRandomValues(buf);
  let out=''; for(let i=0;i<n;i++) out+=all[buf[i]%all.length];
  pwOut.textContent=out; buzz(12);
}
function count(){
  const t=txt.value;
  cW.textContent=(t.trim().match(/\S+/g)||[]).length;
  cC.textContent=t.length;
  cL.textContent=t?t.split(/\n/).length:0;
}
function toCase(m){ txt.value = m==='u'?txt.value.toUpperCase():txt.value.toLowerCase(); count(); buzz(8); }
function b64(enc){
  try{
    txt.value = enc ? btoa(unescape(encodeURIComponent(txt.value)))
                    : decodeURIComponent(escape(atob(txt.value.trim())));
    count(); buzz(8);
  }catch(e){ toastMsg('نص غير صالح لفك الترميز'); }
}
function copyEl(id){
  const t=document.getElementById(id).textContent;
  if(!t||t.includes('اضغط')) return;
  const ta=document.createElement('textarea');
  ta.value=t; document.body.appendChild(ta); ta.select();
  try{ document.execCommand('copy'); toastMsg('تم النسخ'); }catch(e){}
  ta.remove(); buzz(10);
}
function toastMsg(m){ try{ ZV.toast(m); }catch(e){} }
let left=1500, iv=null;
function paint(){
  clock.textContent=String(Math.floor(left/60)).padStart(2,'0')+':'+String(left%60).padStart(2,'0');
}
function toggleTimer(){
  if(iv){ clearInterval(iv); iv=null; tBtn.textContent='تشغيل'; return; }
  tBtn.textContent='إيقاف'; buzz(12);
  iv=setInterval(()=>{
    if(left<=0){ clearInterval(iv); iv=null; tBtn.textContent='تشغيل'; buzz(400); toastMsg('انتهى الوقت'); resetTimer(); return; }
    left--; paint();
  },1000);
}
function resetTimer(){ clearInterval(iv); iv=null; left=1500; paint(); tBtn.textContent='تشغيل'; }
paint();
</script>
</body>
</html>
ZVEOF

echo "ZVIX project files created."
