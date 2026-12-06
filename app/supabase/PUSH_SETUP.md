# Message alerts: one-time setup

Alerts wake a friend's phone when you message them. The alert says only "**@name** · New message":
never the message itself, which stays end-to-end encrypted. Everything below is free.

You do this once. The app works without it (chat just does not alert when the app is closed).

## 1. Firebase (Google's alert delivery)

1. Go to https://console.firebase.google.com and **Add project** (name it anything; turn Analytics off).
2. In the project: **Add app → Android**. Package name must be exactly `com.vitap.vitap_nexus_app`. Skip the other steps.
3. Download **google-services.json** and put it in `android/app/` (next to `build.gradle.kts`).
   It is not secret in the dangerous sense, but keep it out of the public repo (it is in `.gitignore`).
4. **Project settings → Service accounts → Generate new private key.** Keep that JSON file private: it can send alerts as your app.

## 2. The server function

1. Supabase dashboard → **Edge Functions → Deploy a new function** (via editor). Name it `push`.
2. Paste in the contents of `supabase/functions/push/index.ts`.
3. Turn **Verify JWT** OFF for this function, then deploy.
4. **Edge Functions → Secrets**, add two:
   - `FCM_SERVICE_ACCOUNT`: paste the entire JSON from step 1.4.
   - `PUSH_SECRET`: any long random string (you will paste the same one below).

## 3. Tell the database where the function is

In the SQL editor, run `schema.sql` again (it adds the tables and the trigger), then run this
with **your** function address and the same secret you chose:

```sql
insert into public.app_config (key, value) values
  ('push_url',    'https://YOUR-PROJECT-ref.supabase.co/functions/v1/push'),
  ('push_secret', 'THE-SAME-RANDOM-STRING')
on conflict (key) do update set value = excluded.value;
```

## 4. Build and try

Build the app again (it now includes Firebase), open **Social → settings → Message alerts**, switch it on
and allow notifications. Ask a friend to message you while your app is closed.

## What this reveals

Google's delivery service learns that *a notification was sent to your phone* and the sender's
username in it. It never receives message text. Alerts are off until each person switches them on.
