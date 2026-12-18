# Android pilot package

GeoCapture PPHPZ is a native Java Android Activity containing the bundled offline-first GIS interface in a locally served WebView. It does not require the ChatGPT-hosted page to open and contains all of its app-shell assets. The package uses Android runtime location permissions, the system camera/gallery and the Storage Access Framework for saving files.

Android 7+ (API 24), target API 35. Uses WebView, so keep Android System WebView up to date. OSM tiles and authenticated Supabase requests require a network.

Build: install Android SDK platform 35 and official build-tools 35.0.0, Java 17/21 runtime, ECJ Java compiler JAR, zip and unzip. Set ANDROID_BUILD_TOOLS, ANDROID_JAR, ECJ_JAR, APK_KEYSTORE, APK_KEY_ALIAS, APK_KEY_PASS and optionally OUT and WEB_DIR; run android/build-apk.sh. Use an organisation-controlled production signing keystore for future releases and guard it securely. The separately supplied pilot APK uses a temporary pilot signing key; do not assume future APKs will update it in place. Back up and restore before changing packages/signing keys. No keystore or credential is distributed in the source archive.

The cloud dashboard and mobile app require the same Supabase project URL and publishable key, Auth accounts, role assignments and the setup SQL. See the web assets setup folder. No shared database has been provisioned by the source package.

The original v2.2 pilot APK was compiled and its signature verified. The native GPS bridge in this source delivery was restored from the compiled pilot and has been compiled to DEX; it is not a byte-identical reproduction of the original Java source. Physical devices and the live Supabase integration have not yet been tested. Conduct an institutional privacy and permission review before field use. Configure storage quotas and backups for actual programme volumes.
