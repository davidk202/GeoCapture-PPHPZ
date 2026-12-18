GEOCAPTURE CLOUD SETUP
1. Create a new Supabase project. Do not use an existing database containing other applications.
2. Open SQL Editor and execute geocapture.sql once. It creates a PostGIS schema, programme projects, membership, role policies, records and private JPEG storage.
3. Authentication > Users: create/invite the administrator and collectors. Disable public signup in Auth settings; provision users yourself. Use unique strong passwords and confirmed email accounts.
4. Run the commented administrator INSERT at the bottom of geocapture.sql after replacing the example email with your administrator email. Verify the INSERT affected one row.
5. In Supabase obtain the project URL (https://PROJECT.supabase.co) and publishable key. NEVER enter a database password, service-role or secret key into GeoCapture.
6. Open GeoCapture > Cloud. Enter project URL and publishable key, save, and sign in with the provisioned account.
7. Administrator: create a shared project by programme and assign already-provisioned users as collectors or supervisors by email. Collectors can see their own submitted records; supervisors can view all records for assigned projects; administrators can view all shared projects.
8. Collector: select a shared project, Create local project if needed, and enable sync for THAT local project. Records stay local until you enable sync, and will be uploaded on save or when online and signed in. Sync now is also available. Other collectors' records are never copied automatically into device storage. Removing a record locally does not delete the cloud copy.
9. On each phone install the APK and use the same URL/publishable key with the collector's own credentials. Each device has a separate local database; use backup/restore when migrating from browser to APK.
10. Test with non-sensitive sample data and verify RLS using separate collector/supervisor accounts. Test upload, offline/reconnect, photo access and app permissions before using real programme data. Keep device backups secure.
11. Supabase SQL has not been run against a live project by the developer. The app requires a configured Supabase project and successful field testing. Photo and database storage quotas may require a paid hosting plan.

12. Existing GeoCapture projects: run inventory-upgrade.sql in SQL Editor to add inventory details and spatial line/area geometry (additive migration). New projects using the current combined geocapture.sql already include this migration. Review access to collector contact information; project supervisors and administrators can view it.
