# china_shop_sourcing

Monorepo for the China Shop Sourcing marketplace platform (buyer, seller, admin, delivery).

## Apps

| App | Path | Stack |
|-----|------|-------|
| Mobile | `apps/mobile` | Flutter (Android/iOS) |
| Web | `apps/web` | Next.js 14 + Tailwind (all roles) |

## Brand

- Primary red: `#E53935`
- Flash sale yellow: `#FFD600`

## Quick start

```bash
# Web (http://localhost:3004)
npm install
cp apps/web/.env.example apps/web/.env.local
npm run dev:web

# Mobile
cd apps/mobile
flutter pub get
flutter run

# Production APK (live API, no IoTec secrets in the app)
./scripts/build_live_apk.sh

# Mobile sandbox APK (local API + sandbox IoTec)
./scripts/build_sandbox_apk.sh
```

## Deploy web (custom hosting)

```bash
npm run build:web
# Upload apps/web/out/ to your host public_html
```

See [docs/WEB_DEPLOY.md](docs/WEB_DEPLOY.md) and [docs/FIREBASE_WEB.md](docs/FIREBASE_WEB.md).

## Backend

Firebase project: `campus-shoppers` — Auth, Firestore, Cloud Functions, Cloudinary images.
