# GeoCapture PPHPZ v2.2 — Inventory pilot
Mobile-first field GIS, Android native WebView package and web administrator dashboard. Programme templates: Housing, Agriculture, Water and sanitation, Climate change, Solid waste management, Land governance, Other.

## Source layout
- `docs/index.html`, `style.css`, `app.js`: user interface, GPS/photo capture, asset inventory, project management, offline IndexedDB, maps, point/line/polygon measurements, and GIS exports.
- `docs/cloud.js`: Supabase authentication, project memberships, map and synchronisation.
- `docs/setup/geocapture.sql`: full PostgreSQL + PostGIS installation for a fresh database.
- `docs/setup/inventory-upgrade.sql`: additive migration for older GeoCapture installations only.
- `android/src/`: native Java WebView shell, camera/gallery and Android location bridge.
- `android/AndroidManifest.xml` and `android/build-apk.sh`: APK configuration and build instructions.

The web files and SQL scripts are byte-for-byte copies of the assets bundled in the v2.2 Inventory pilot package. The original v2.0 native source is retained with its v2.2 GPS bridge restored from the compiled pilot behaviour; the restored source compiles and is not asserted to be byte-for-byte identical to the original Java source or APK. This archive contains no database credentials, user records or signing secrets.

## Run locally
From the project directory, run `python -m http.server 8000 --directory docs` and open `http://localhost:8000` in your browser. For phone/browser deployment use HTTPS; the Android app bundles these files locally. Internet is needed for map tiles and cloud operations.

## Deploy web version
Upload this folder's contents to a GitHub repository, then use Settings > Pages > Deploy from a branch > main > /docs. Public Pages hosts the application code, not the Supabase data. Get approval for publishing PPHPZ branding. The Site already has a private deployed version; keep access permissions unchanged until an approved wider rollout. Never add secrets, backups, photos or personal data to GitHub.

## Configure cloud
Read docs/setup/README.txt. Create a NEW Supabase project, run docs/setup/geocapture.sql, create Auth users and bootstrap one administrator. Configure the same project URL and publishable key on the Android app and the web app using the Cloud tab. This source has no credentials. Signed-in admins create programme projects and assign collector/supervisor roles. Collector data is local until a shared project is explicitly linked and sync enabled. Uploads retry on reconnect via the app while signed in or use Sync now; the app does not perform background sync when closed. Cloud records and photos are read according to membership; local deletes do not delete remote data. The dashboard shows shared submissions on a map and exports GeoJSON.

## Build native APK
See android/README.md and android/build-apk.sh. The native Java shell bundles app assets in a WebView and uses device camera/gallery, location permission and file-save intents. The separately provided signed APK is a pilot, not a Play Store release. Use your organisation's permanent private signing key for production updates.

## Verify before production
- Automated checks: node --check docs/app.js; node --check docs/cloud.js; node --check docs/sw.js; node tests/check.mjs.
- The original pilot APK compiled, signed and verified using Android build tools. Restored Java source compiled to DEX; no newly signed APK was issued with this archive.
- Live backend and Android device behaviour are NOT tested yet.
- Use non-sensitive test records to check collector/supervisor/admin isolation, storage policy, offline capture, retries, map display, backups and exports.
- Photos and location data are sensitive. Sign out or lock devices, back up securely and obtain data collection consent. Revoke membership when staff leave; their local device copies still require independent secure cleanup.
- Map tiles need internet and the OSM tile provider's usage policy applies.

Leaflet licence notice is in docs/leaflet-license.txt. PPHPZ branding from official website, subject to organisational permission.
