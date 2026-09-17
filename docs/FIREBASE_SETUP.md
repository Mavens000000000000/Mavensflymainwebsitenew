# Firebase Setup — one-time, ~3 minutes

The app runs on built-in sample data until this is done, so nothing is
blocked or broken in the meantime.

## Step 1 — Create the project
1. Open https://console.firebase.google.com and sign in with your Google
   account (m.mukhtar.ali445@gmail.com).
2. Click **Create a project** → name it `mavensfly` → Google Analytics is
   optional (OK to disable) → **Create**.

## Step 2 — Add a Web app and copy the config
1. On the project overview page, click the **`</>` (Web)** icon.
2. App nickname: `MavensFly Web` → **Register app**.
3. Firebase shows a code block like:
   ```js
   const firebaseConfig = {
     apiKey: "AIza....",
     authDomain: "mavensfly.firebaseapp.com",
     projectId: "mavensfly",
     storageBucket: "mavensfly.appspot.com",
     messagingSenderId: "123456789",
     appId: "1:1234:web:abcd"
   };
   ```
4. **Copy that whole block and paste it into the chat** — the six values go
   into [lib/data/firebase/firebase_bootstrap.dart](../lib/data/firebase/firebase_bootstrap.dart).
   (These are publishable client identifiers, not secrets — safe to share.)

## Step 3 — Enable Firestore
1. Build → **Firestore Database** → **Create database**.
2. Location: `eur3` or `asia-south1` (either is fine) → **Production mode**.
3. Open the **Rules** tab and replace the contents with the rules from
   [firestore.rules](../firestore.rules) → **Publish**.

## Step 4 — Enable admin login
1. Build → **Authentication** → **Get started**.
2. Sign-in method → enable **Email/Password**.
3. Users tab → **Add user**: your email + a strong password.
   This becomes the admin-panel login.

## Step 5 — Storage: not needed
Firebase Storage is not used by this project. `pubspec.yaml` has no
`firebase_storage` dependency; payment receipts and customer documents
are stored as base64 data URIs inside Firestore, and supplier documents
are Google Drive links written server-side (see `docs/specs/booking-crm.md`,
D7). The `storageBucket` value in the config block is boilerplate and
nothing reaches it. Do not enable Storage — a bucket nothing writes to
is a place to look for receipts that will never be there.

That's it. Once the config values are pasted into the code and the app is
rebuilt, the storefront reads packages from Firestore, and inquiries/bookings
flow into the admin panel.
