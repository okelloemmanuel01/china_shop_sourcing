# Deploy China Shop Sourcing Web to DreamHost

Do these in order. The website is static files only. DreamHost does **not** run the Node API — that must already be live on HTTPS (Vercel or a VPS).

Replace `shop.yourdomain.com` with your real domain.

---

## Step 1 — Prepare DreamHost

1. Log in to the [DreamHost panel](https://panel.dreamhost.com/).
2. Open **Manage Websites** → add hosting to `shop.yourdomain.com` (or your domain).
3. On the **Content** tab, write down:
   - **Website directory** (looks like `/home/USERNAME/shop.yourdomain.com`)
   - **SFTP host** (machine name)
   - **SFTP username**
4. Enable **Let’s Encrypt HTTPS** for that domain. Wait until `https://shop.yourdomain.com` loads (even if it still shows the DreamHost placeholder).
5. Do **not** turn on Passenger / Node. This site is HTML/CSS/JS only.

---

## Step 2 — Allow the domain in Firebase

1. Open [Firebase Console](https://console.firebase.google.com/) → project **campus-shoppers**.
2. **Authentication** → **Settings** → **Authorized domains**.
3. Add `shop.yourdomain.com` (and `www.shop.yourdomain.com` if you use www).
4. Confirm **Email/Password** and **Google** are enabled under **Sign-in method**.

---

## Step 3 — Set production env on your computer

From the China Shop Sourcing repo root:

```bash
cp apps/web/.env.example apps/web/.env.local
```

If `.env.local` already exists, edit it instead. Set these (the rest can stay as they are):

```bash
NEXT_PUBLIC_SITE_URL=https://shop.yourdomain.com
NEXT_PUBLIC_API_URL=https://YOUR-LIVE-API-URL
NEXT_PUBLIC_IOTEC_USE_SANDBOX=false
```

`NEXT_PUBLIC_API_URL` must be a public **https://** API. Do not leave `localhost` — DreamHost visitors cannot reach your laptop.

Keep the existing Firebase keys (`NEXT_PUBLIC_FIREBASE_API_KEY`, `NEXT_PUBLIC_FIREBASE_APP_ID`, etc.).

---

## Step 4 — Build

From the China Shop Sourcing repo root:

```bash
./scripts/build_web.sh
```

When it succeeds you will have:

| Output | Path |
| --- | --- |
| Folder to upload | `apps/web/out/` |
| Zip (optional) | `dist/pikup-web-dreamhost.zip` |

If the script stops because the API URL is localhost, go back to Step 3.

---

## Step 5 — Upload to DreamHost

Upload the **inside** of `apps/web/out/`, not the `out` folder itself. After upload, the website directory must contain `index.html`, `.htaccess`, `_next/`, `login/`, and so on.

### Option A — SFTP (FileZilla, Cyberduck)

1. Protocol: **SFTP**
2. Port: **22**
3. Host / user / password: from Step 1
4. Remote folder: the website directory (`/home/USERNAME/shop.yourdomain.com`)
5. Turn on **show hidden files** so `.htaccess` is included
6. Upload everything from `apps/web/out/`
7. Delete `quickstart.html` if DreamHost left it there

### Option B — Panel file manager + zip

1. Upload `dist/pikup-web-dreamhost.zip` into the website directory
2. Extract it there
3. Delete `quickstart.html` if present

Permissions: folders `755`, files `644`.

---

## Step 6 — Check the live site

Open `https://shop.yourdomain.com/` and confirm:

1. It redirects to `/login/` (or a role home if you are already signed in)
2. Buyer sign-in works → home and flash sales load
3. Seller → `/seller/products/`
4. Admin → `/admin/`

| Problem | Fix |
| --- | --- |
| Google sign-in: unauthorized domain | Repeat Step 2 |
| Site loads, data/login API fails | `NEXT_PUBLIC_API_URL` was wrong — fix Step 3, rebuild, re-upload |
| HTTP does not jump to HTTPS | Let’s Encrypt not enabled yet (Step 1) |
| 500 error | Make sure `.htaccess` uploaded; do not enable Passenger |
| DreamHost welcome page | `index.html` is missing or still sitting inside an extra `out/` folder |

---

## Later updates

1. Change code or env as needed
2. Run `./scripts/build_web.sh` again
3. Overwrite the website directory with the new `apps/web/out/` contents
4. Keep `.htaccess` in place
