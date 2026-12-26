"""Complète le projet Android du Carnet Micky généré par `flutter create`."""
import pathlib
import re
import shutil

root = pathlib.Path(__file__).resolve().parent.parent
android = root / "android"
app = android / "app"

# --- AndroidManifest.xml ---
manifest = app / "src/main/AndroidManifest.xml"
m = manifest.read_text()

permissions = """
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.USE_BIOMETRIC"/>
"""
m = re.sub(r"(<manifest[^>]*>)", r"\1" + permissions, m, count=1)


queries = """
        <intent>
            <action android:name="android.media.action.IMAGE_CAPTURE" />
        </intent>
"""
if "<queries>" in m:
    m = m.replace("<queries>", "<queries>" + queries, 1)
else:
    m = m.replace("</manifest>", "    <queries>" + queries + "    </queries>\n</manifest>", 1)

m = re.sub(r'android:label="[^"]*"', 'android:label="Carnet Micky"', m, count=1)
# moteur d'affichage Skia (plus stable qu'Impeller sur certains GPU Mali, dont les Galaxy Tab récentes)
# « Partager › Mes inspirations » depuis Pinterest, la galerie, le navigateur… : l'image est rangée sans quitter l'appli d'où l'on partage
share = """        <activity
            android:name=".ShareActivity"
            android:exported="true"
            android:label="Mes inspirations"
            android:excludeFromRecents="true"
            android:taskAffinity=""
            android:theme="@android:style/Theme.Translucent.NoTitleBar">
            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="image/*" />
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="text/plain" />
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND_MULTIPLE" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="image/*" />
            </intent-filter>
        </activity>
        <meta-data android:name="com.google.mlkit.vision.DEPENDENCIES" android:value="subject_segment" />
"""
m = m.replace("</application>", share + "    </application>", 1)
m = m.replace("</application>", '        <meta-data android:name="io.flutter.embedding.android.EnableImpeller" android:value="false" />\n    </application>', 1)
manifest.write_text(m)

# --- empreinte (local_auth) : l'activité doit être une FlutterFragmentActivity ---
for main in (app / "src/main").rglob("MainActivity.*"):
    t = main.read_text()
    t = t.replace("io.flutter.embedding.android.FlutterActivity", "io.flutter.embedding.android.FlutterFragmentActivity")
    t = re.sub(r"\bFlutterActivity\b", "FlutterFragmentActivity", t)
    # l'écran à sa fréquence maximale (120 Hz sur les Galaxy Tab) : le trait suit la pointe de plus près
    if main.suffix == ".kt":
        body = """class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        @Suppress("DEPRECATION")
        val d = windowManager.defaultDisplay
        val now = d.mode
        val best = d.supportedModes
            .filter { it.physicalWidth == now.physicalWidth && it.physicalHeight == now.physicalHeight }
            .maxByOrNull { it.refreshRate }
        if (best != null) {
            val a = window.attributes
            a.preferredDisplayModeId = best.modeId
            window.attributes = a
        }
    }

    /** Détourage : isole le sujet d'une photo, sur l'appareil (ML Kit). */
    override fun configureFlutterEngine(flutterEngine: io.flutter.embedding.engine.FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        io.flutter.plugin.common.MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "carnet/cut").setMethodCallHandler { call, result ->
            val bytes = call.arguments as? ByteArray
            val bmp = if (bytes == null) null else android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            if (call.method != "cut" || bmp == null) {
                result.success(null)
            } else {
                val options = com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions.Builder().enableForegroundBitmap().build()
                val seg = com.google.mlkit.vision.segmentation.subject.SubjectSegmentation.getClient(options)
                seg.process(com.google.mlkit.vision.common.InputImage.fromBitmap(bmp, 0))
                    .addOnSuccessListener { r ->
                        val fg = r.foregroundBitmap
                        kotlin.concurrent.thread {
                            val out = java.io.ByteArrayOutputStream()
                            fg?.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, out)
                            runOnUiThread { result.success(if (fg == null) null else out.toByteArray()) }
                            seg.close()
                        }
                    }
                    .addOnFailureListener { e ->
                        val wait = (e as? com.google.mlkit.common.MlKitException)?.errorCode == com.google.mlkit.common.MlKitException.UNAVAILABLE
                        result.error(if (wait) "wait" else "cut", e.message, null)
                        seg.close()
                    }
            }
        }
    }
}
"""
        t, n = re.subn(r"class MainActivity\s*:\s*FlutterFragmentActivity\(\)\s*(\{\s*\})?", lambda _: body, t, count=1)
        if n != 1:
            raise SystemExit("MainActivity inattendue")
        # le partage : une petite activité à part, sans lancer le carnet. Il rangera l'image à sa prochaine ouverture.
        pkg = re.search(r"^package .*$", t, re.M)[0]
        (main.parent / "ShareActivity.kt").write_text(pkg + """

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.widget.Toast
import java.io.File

class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val i = intent
        @Suppress("DEPRECATION")
        val uris: List<Uri> = when (i.action) {
            Intent.ACTION_SEND_MULTIPLE -> i.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: arrayListOf()
            else -> listOfNotNull(i.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
        }
        val text = i.getStringExtra(Intent.EXTRA_TEXT) ?: ""
        kotlin.concurrent.thread {
            var n = 0
            try {
                val dir = File(filesDir, "bac_inbox")
                dir.mkdirs()
                val t = System.currentTimeMillis()
                for ((k, u) in uris.withIndex()) {
                    try {
                        val part = File(dir, "${t}_$k.part")
                        contentResolver.openInputStream(u)?.use { a -> part.outputStream().use { b -> a.copyTo(b) } }
                        if (part.length() > 0 && part.renameTo(File(dir, "${t}_$k.img"))) n++
                    } catch (e: Exception) {
                        android.util.Log.w("Carnet", "partage", e)
                    }
                }
                if (n == 0 && text.contains("http")) {
                    val part = File(dir, "${t}_l.part")
                    part.writeText(text)
                    if (part.renameTo(File(dir, "${t}_l.url"))) n++
                }
            } catch (e: Exception) {
                android.util.Log.w("Carnet", "partage", e)
            }
            runOnUiThread {
                val msg = if (n == 0) "Rien à ajouter ici" else if (n == 1) "Ajouté à tes inspirations" else "$n images ajoutées à tes inspirations"
                Toast.makeText(applicationContext, msg, Toast.LENGTH_SHORT).show()
                finish()
            }
        }
    }
}
""")
    main.write_text(t)
    print(t)

# --- build.gradle de l'appli (Groovy ou Kotlin) ---
gradle = app / "build.gradle"
kts = app / "build.gradle.kts"
if gradle.exists():
    g = gradle.read_text()
    g = re.sub(r"compileOptions\s*\{", "compileOptions {\n        coreLibraryDesugaringEnabled true", g, count=1)
    g = re.sub(r"minSdk\s*=?\s*flutter\.minSdkVersion", "minSdk = 24", g)
    g = re.sub(r"ndkVersion\s*=?\s*flutter\.ndkVersion", 'ndkVersion = "27.0.12077973"', g)
    # signature stable : toujours la même clé, pour pouvoir mettre à jour l'appli
    signing = '''
    signingConfigs {
        stable {
            storeFile file("${rootProject.projectDir}/../ci/debug.keystore")
            storePassword "android"
            keyAlias "androiddebugkey"
            keyPassword "android"
        }
    }

    buildTypes {'''
    g = re.sub(r"\n\s*buildTypes\s*\{", "\n" + signing, g, count=1)
    g = re.sub(r"signingConfig\s*=?\s*signingConfigs\.debug", "signingConfig = signingConfigs.stable", g)
    # pas de réduction R8 : elle cassait la programmation des notifications
    # (« Missing type parameter » dans flutter_local_notifications)
    g = g.replace("signingConfig = signingConfigs.stable", "signingConfig = signingConfigs.stable\n            minifyEnabled false\n            shrinkResources false", 1)
    if "signingConfigs.stable" not in g.split("signingConfigs {")[-1]:
        raise SystemExit("signature non configurée")
    g += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n    implementation 'com.google.android.gms:play-services-mlkit-subject-segmentation:16.0.0-beta1'\n}\n"
    gradle.write_text(g)
elif kts.exists():
    g = kts.read_text()
    g = re.sub(r"compileOptions\s*\{", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", g, count=1)
    g = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 24", g)
    g = re.sub(r"ndkVersion\s*=\s*flutter\.ndkVersion", 'ndkVersion = "27.0.12077973"', g)
    signing = '''
    signingConfigs {
        create("stable") {
            storeFile = file("${rootProject.projectDir}/../ci/debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
    }

    buildTypes {'''
    g = re.sub(r"\n\s*buildTypes\s*\{", "\n" + signing, g, count=1)
    g = re.sub(r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)', 'signingConfig = signingConfigs.getByName("stable")', g)
    g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n    implementation("com.google.android.gms:play-services-mlkit-subject-segmentation:16.0.0-beta1")\n}\n'
    kts.write_text(g)
else:
    raise SystemExit("build.gradle introuvable")

# --- versions d'Android Gradle Plugin, Kotlin et Gradle ---
for name in ("settings.gradle", "settings.gradle.kts"):
    s = android / name
    if s.exists():
        t = s.read_text()
        t = re.sub(r'(id\(?\s*"com\.android\.application"\)?\s*version\s*)"[^"]+"', r'\1"8.7.3"', t)
        t = re.sub(r'(id\(?\s*"org\.jetbrains\.kotlin\.android"\)?\s*version\s*)"[^"]+"', r'\1"2.1.0"', t)
        s.write_text(t)

wrapper = android / "gradle/wrapper/gradle-wrapper.properties"
w = wrapper.read_text()
w = re.sub(r"distributionUrl=.*", r"distributionUrl=https\\://services.gradle.org/distributions/gradle-8.10.2-all.zip", w)
wrapper.write_text(w)

# --- règles ProGuard (au cas où la réduction serait réactivée) ---
(app / "proguard-rules.pro").write_text(
    "-keep class com.dexterous.** { *; }\n"
    "-keepattributes Signature\n"
    "-keepattributes *Annotation*\n"
    "-keep class com.google.gson.reflect.TypeToken { *; }\n"
    "-keep class * extends com.google.gson.reflect.TypeToken\n"
)

# --- icônes ---
for density in ("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"):
    dest = app / f"src/main/res/mipmap-{density}/ic_launcher.png"
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy(root / f"ci/icons/{density}.png", dest)

print("Projet Android complété.")
print(manifest.read_text())
print((gradle if gradle.exists() else kts).read_text())
