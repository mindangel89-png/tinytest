# TinyTest authentication setup (Supabase)

This folder contains the backend foundation for student accounts.

## Registration model
- Students register with username, password, recovery email, and display name.
- Supabase Auth stores the password securely; it is never stored in the profiles table.
- The database trigger creates a profile with role=student and status=pending.
- A trusted teacher/admin must approve the account before it can access learning features.
- Public registration cannot choose a role.

## Deploy
1. Create a Supabase project.
2. In SQL Editor, run `schema.sql`.
3. Then run `vocabulary-progress.sql` to create the per-student vocabulary history table.
4. In Project Settings > API, copy the Project URL and anon/public key.
5. Deploy the Edge Function in `functions/login-by-username/index.ts` as `login-by-username`.
6. Set function secrets: SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY. Never put the service-role key in website code or GitHub.
7. Configure Auth > URL Configuration: Site URL is the TinyTest GitHub Pages URL; add that URL and its password-reset callback URL to Redirect URLs.
8. Configure Auth email templates/SMTP so recovery messages can be delivered.
9. Set up the first teacher/admin account through a trusted one-time admin process. Do not make a public signup form capable of assigning teacher/admin roles.

## Important
The schema and function are backend scaffolding. They do not become active until deployed to your own Supabase project. The current GitHub Pages app still needs its frontend login/registration/approval screens wired to the project before it can enforce sign-in. Do not publish service-role keys. Use RLS and server-side Edge Functions for approval and attempt creation/submission.

Vocabulary progress is stored once per student and word in `vocabulary_progress`; students can read only their own records. The website frontend still needs to connect Supabase Auth and this table before cross-device progress works.

Username login is proxied through the Edge Function so the browser does not need to reveal the recovery email. Password recovery should use the verified email address entered at registration via Supabase Auth's password-reset flow.
