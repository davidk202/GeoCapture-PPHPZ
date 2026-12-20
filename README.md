# GeoCapture v3.3 pilot
Offline-first spatial inventory, Android and web; Supabase/PostGIS backend.
## Upgrade
Version 3.1 adds sector classification, standard asset types, team account registration and scoped project officers. Existing v3.0 users run docs/setup/team-upgrade.sql after backup before installing the v3.3 preapproval migration. The original Android package ID and signing certificate are retained for compatible in-place updates.
Back up all device records using Export data > Download backup. Back up the Supabase database and photos using the organisation's approved procedure. Existing v2.2 users run docs/setup/v3-upgrade.sql followed by docs/setup/team-upgrade.sql in the same project SQL Editor. New installations run docs/setup/geocapture.sql. No new Supabase project required. The prior database functions and record schema remain available. Reconnect using the same publishable key and Auth account.
## Survey forms
Projects > Survey form: local project-specific questions, seven types, required validation, and simple conditions on earlier choice/yes-no fields. Seven sector templates. Existing records retain their schema/answers. Cloud > Survey forms & review: administrators publish a shared questionnaire; collectors explicitly download the form to the matching local project before fieldwork. Custom fields supplement the standard inventory, and answers and form definition are included as JSON columns in exports. Form validations are client-side pilot functionality, not server-enforced.
## Mapping
Projects > Map layers imports WGS84 GeoJSON FeatureCollections as on-device reference overlays. Map layer toggles in the map overview. Reference layers are not survey submissions or automatically synchronized. Capture > line/area > Start GPS track repeatedly samples location while the capture dialog is open; Stop GPS track, review vertices, save. Not background navigation or survey-grade positioning.
## Review
After running the migration, cloud roles admin/supervisor may approve or return a record with a comment. The server checks the record revision and role and appends a review event; a later record edit changes its server-generated revision and appears pending. Review is a workflow indicator, not an immutable ledger of photo files or published data. Collectors can view their own review outcomes. Correct records locally and sync again. Test authorization with separate accounts before operational rollout.
## Hosting and build
Serve docs over HTTPS. For GitHub Pages, use Settings > Pages > Deploy from a branch > main > /docs. Keep source repo private; static frontend is publicly accessible unless protected. Never publish secrets, backup data or survey photos. Android build instructions: android/README.md. Signing key is not part of this archive; current signed APK uses the earlier pilot certificate.
## Verification and limitations
JS syntax, GIS exports/geometry, form template normalization, and browser form creation/capture display checked. Android build and signature are verified for this release; no physical device test was performed. Live Supabase migration, permission isolation, mobile GPS, photo upload, synchronization and review require pilot testing. XLSForm import, background tracking, multiple photos per record, offline imagery, satellite providers, GeoPackage and automated reporting remain future work.

## Team workflow
See docs/setup/README.txt for email registration, approval and assignment. Officer access is server-approved, not granted by signup metadata. New project sectors are the seven requested labels; legacy values remain readable. Enumerators open assigned shared projects for offline work and submit when online. One active upload link is supported. Use dedicated user devices: local data is not isolated between people sharing an unlocked device. Live Auth and RLS testing is required; no real data should be collected until validated.

## Other asset type (v3.1.1)
Other is always available, including in previously created projects. Specify the actual asset type when selected; the mandatory field is hidden for all other choices. Saved as survey_metadata.asset_type_other and included in GIS exports. No new SQL migration is needed after v3.1. Older records are retained; legacy Other records without a specification require it only when edited.

## v3.2 update
Dump site is a standard asset and is available for existing projects. Existing connection preferences are preserved; fresh installations use the public client connection in docs/connection.js. Never put a confidential key or password in that file. Password recovery requires a configured Supabase email provider and a staff-accessible HTTPS recovery URL on the redirect allowlist; set recoveryRedirect in connection.js to the approved hosted deployment. Live authentication and recovery have not been tested. Android uses a native inset-aware container to avoid overlapping status/navigation bars; verify on actual Android devices.

## v3.3 update — preapproved officers

Existing v3.2 deployments: back up the database, then execute only docs/setup/officer-preapproval.sql in the same Supabase SQL Editor after the team upgrade. No new Supabase project is required. New deployments use docs/setup/geocapture.sql. Keep email confirmation and secure email change enabled. In Team workspace, an administrator can save an officer's full name and email; the role becomes active when the officer verifies the matching address and signs in. Existing verified users refresh or sign in again. The existing manual approval workflow and project memberships remain intact. Removing an email preapproval does not revoke separate approvals or project memberships.

### Updating an existing GitHub repository

1. Back up or commit your current repository before replacing files.
2. Extract this ZIP and open the GeoCapture directory.
3. Copy the contents (docs, android, tests, README.md, .gitignore) into the root of your existing repository. Merge/replace the supplied files; do not delete the repository's .git directory. If you customized docs/connection.js, preserve your existing public Supabase project URL, publishable key and valid password-recovery redirect.
4. Commit and push to the existing branch. In GitHub Settings > Pages, choose Deploy from a branch, the appropriate branch (normally main), and /docs. If GitHub Pages URL differs from the current site, add the appropriate staff-accessible HTTPS confirmation/recovery URL to Supabase Authentication > URL Configuration.
5. After Pages deploys, refresh the site and verify the team workspace. Run node tests/check.mjs and node tests/officer-check.mjs from the extracted GeoCapture root to check the bundled files.

Do not upload signing keys, credentials, field photos or backups to GitHub. This archive contains the public-client connection only; access control is enforced in Supabase. Signed APK v3.3 uses the same package ID and certificate as the previous v3.2 pilot with an incremented version code; verify backup/restore and the in-place update on a test phone before a fleet rollout. The preapproval SQL must be applied and verified once for both web and Android clients.
