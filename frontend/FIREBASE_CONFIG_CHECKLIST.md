## Firebase Console Configuration Checklist for Development

### Step 1: Verify Web App Registration
1. Go to Firebase Console → **Settings** (gear icon, top-left)
2. Click **Project Settings**
3. In the **"Your apps"** section at the bottom, look for your **Web app** (should show `celebrityhousing-be150`)
   - ✓ If it exists, verify the credentials match your main.dart
   - ✗ If missing, click `</>` to register a new web app and use the provided config in main.dart

### Step 2: Enable Authentication Methods
1. Go to **Build** section (left sidebar) → **Authentication**
2. Click **Get Started**
3. Under **Sign-in method** tab, enable:
   - ✓ **Email/Password** (required for your signUp and signIn)
     - Click the row and toggle **Enable** to ON
     - Make sure "Email enumeration protection" is enabled for security
   - Note: Phone, Google, Facebook, etc. are optional

### Step 3: Configure Authentication for Localhost
1. In Authentication page → **Settings** tab
2. Scroll down to **Authorized domains**
3. Add these domains:
   ```
   localhost:8080
   localhost:3000
   127.0.0.1:8080
   127.0.0.1:3000
   ```
4. These allow local development on common Flutter Web ports (default is port 8080)

### Step 4: Set Up Firestore Database
1. Go to **Build** section (left sidebar) → **Firestore Database**
2. Click **Create database**
3. Select **Start in test mode** (for development only - change to production before deploying)
4. Choose region closest to you (e.g., `us-central1` or `europe-west1`)
5. Click **Enable**

### Step 5: Configure Firestore Security Rules (Important!)
1. In Firestore → **Rules** tab
2. Replace the default rules with development rules:

```firestore
rules_version = '2';

service cloud.firestore {
  match /databases/{database}/documents {
    // Allow development: Anyone can read/write
    // ⚠️ IMPORTANT: Replace this with proper auth rules before production!
    match /{document=**} {
      allow read, write: if true;
    }
  }
}
```

3. Click **Publish** to apply the rules

### Step 6: Verify Firestore Collection Setup
1. Still in Firestore Database
2. Look for the **"users"** collection
   - ✗ If missing, create it:
     - Click **Start collection**
     - Collection ID: `users`
     - Add document ID: `default` (or let it auto-generate)
     - Click **Save** (you can delete this dummy document later)

### Step 7: Check Firebase Realtime Configuration
1. Go to **Project Settings** → **Service Accounts** tab
2. Verify **Database URL** is shown (looks like `https://celebrityhousing-be150.firebaseio.com`)
3. This confirms Firestore is properly initialized

### Step 8: Test CORS Configuration
1. Go to **Project Settings** → **App verification**
   - Verify your domain is listed or will be auto-verified
2. For localhost development, Firebase typically handles this automatically
3. If you get CORS errors, try:
   - Clear browser cache: `Ctrl+Shift+Delete` → Clear all
   - Hard refresh: `Ctrl+Shift+R`
   - Try incognito/private mode

### Step 9: Enable Logging & Debug Features (Optional but Helpful)
1. In your browser's Developer Tools (`F12`)
2. Enable Firebase debug logging:
   - Go to **Console** tab
   - Paste this:
     ```javascript
     firebase.database.enableLogging(true);
     // or for Firebase Auth debugging
     firebase.auth.enableLogging(true);
     ```
   - This will show Firebase errors in the console

### Step 10: Final Verification Checklist
- [ ] Email/Password authentication is **ENABLED** in Authentication → Sign-in methods
- [ ] Firestore Database is created and in **test mode**
- [ ] Localhost domains are added to **Authorized domains** in Auth settings
- [ ] Firestore **Security Rules** are set to allow read/write (for dev)
- [ ] No errors in browser console (`F12` → Console tab)
- [ ] No 401/403 errors in Network tab (`F12` → Network tab)
- [ ] `"✓ Firebase initialized successfully"` appears in console

---

## Common Error Solutions

### Error: "Auth instance initialization failed"
- Go to **Authentication** → **Sign-in methods** and enable **Email/Password**

### Error: "Permission denied" (Firestore)
- Go to **Firestore** → **Rules** and set to:
  ```
  allow read, write: if true;  // Development only!
  ```

### Error: "CORS error" or 403 Forbidden
- Add `localhost` domains to **Authentication** → **Settings** → **Authorized domains**
- Clear browser cache and hard refresh (`Ctrl+Shift+R`)

### Error: "Firestore database not found"
- Go to **Firestore Database** and click **Create database**
- Select **Start in test mode** and your nearest region

### Error: "Invalid API key"
- Verify your API key in main.dart matches **Project Settings** → **Your apps** → **Web**
- The key should start with `AIzaSy...`

---

## Quick Port Reference
Flutter Web defaults to these ports:
- **Port 8080**: Standard (run `flutter run -d chrome`)
- **Port 3000**: Alternative (run `flutter run -d chrome --web-port=3000`)

Make sure these are added to **Authorized domains** in Firebase Auth.
