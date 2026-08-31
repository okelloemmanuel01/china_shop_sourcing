# Firebase setup for China Shop Sourcing Web

Project: **campus-shoppers**

## Web app keys

Create `apps/web/.env.local`:

```bash
NEXT_PUBLIC_FIREBASE_API_KEY=your_web_api_key
NEXT_PUBLIC_FIREBASE_AUTH_DOMAIN=campus-shoppers.firebaseapp.com
NEXT_PUBLIC_FIREBASE_PROJECT_ID=campus-shoppers
NEXT_PUBLIC_FIREBASE_STORAGE_BUCKET=campus-shoppers.firebasestorage.app
NEXT_PUBLIC_FIREBASE_MESSAGING_SENDER_ID=591332015031
NEXT_PUBLIC_FIREBASE_APP_ID=your_web_app_id
```

Get values from Firebase Console → Project settings → Your apps → Web.

## Mobile (unchanged)

Flutter app lives in `apps/mobile/`. Android keys are in `apps/mobile/lib/firebase_options.dart`.

## Shared Firestore collections

Both mobile and web read/write:

- `users`, `shops`, `products`, `orders`, `wallets`, `transactions`

Flash sale fields on products:

- `discount_price` — sale price
- `is_flash_sale` — show on home slideshow / flash sales grid

## Google Sign-In on web

1. Enable Google provider in Firebase Auth
2. Add authorized domain for your hosted URL
3. Restart dev server: `npm run dev:web`
