# Put the GLANCE backend online for free (Render + Neon + Brevo)

Free plan notes: the server sleeps after 15 min without requests; the first request after that takes about 1 minute.
Render's free plan blocks Gmail SMTP, so codes are sent through Brevo (free, 300 e-mails/day) from glance.healthtech@gmail.com.

## 0. Put this branch on GitHub (Claude cannot push to your repo)
```
git fetch C:\path\to\glance-pr.bundle claude/project-thread-yguyo9:glance-fixes
git checkout glance-fixes
git push -u origin glance-fixes
```

## 1. Database: Neon (free Postgres, does not expire)
1. neon.tech > Sign up > Create project (region: AWS Asia Pacific Singapore).
2. Dashboard > Connect > copy the connection string (starts with `postgresql://`, ends with `?sslmode=require`).

## 2. E-mail: Brevo
1. brevo.com > Sign up free.
2. Senders, domains & dedicated IPs > Senders > Add sender: `glance.healthtech@gmail.com`, then click the link Brevo e-mails to that inbox.
3. SMTP & API > API keys > Generate a new API key > copy it.

## 3. Encryption key (once, keep it forever)
`python -c "import base64,os;print(base64.b64encode(os.urandom(32)).decode())"`
Losing or changing it makes all saved patient data unreadable.

## 4. Render
1. render.com > Sign up with GitHub > allow access to `GLANCE-APP`.
2. New > Blueprint > pick `GLANCE-APP`, branch `glance-fixes`. Render reads `render.yaml`.
3. Fill the 3 empty values:
   - `DATABASE_URL` = Neon string from step 1
   - `AES_ENCRYPTION_KEY` = key from step 3
   - `BREVO_API_KEY` = key from step 2
4. Apply. The first build takes about 5-10 min.
5. Push notifications: Firebase console > Project settings > Service accounts > Generate new private key.
   In Render: glance-api > Environment > Secret Files > Add: name `firebase.json`, paste the file content > Save.

Already set by render.yaml: `GOOGLE_CLIENT_IDS=982291798560-lubvmfooj4uc5c1jv9ud9f2mil1jch3s.apps.googleusercontent.com`,
`SMTP_FROM_EMAIL=glance.healthtech@gmail.com`, `EMAIL_BACKEND=brevo`, `TASK_RUNNER=inline`, `STORAGE_BACKEND=database`,
`FIREBASE_CREDENTIALS_PATH=/etc/secrets/firebase.json`, `JWT_SECRET_KEY` (generated).

## 5. Check and connect the app
- Open `https://glance-api.onrender.com/v1/health` (use the URL Render shows on the service page). It should say `healthy`.
- In `lib/core/config/app_config.dart` set `defaultValue: 'https://glance-api.onrender.com/v1'`.
