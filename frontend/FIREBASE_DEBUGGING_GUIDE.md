## 🔧 Firebase Debugging Guide - Quick Start

### When You See "Authentication error"

**Step 1: Open Developer Console in Browser**
1. Press `F12` while your app is running in Chrome
2. Go to **Console** tab
3. Look for these messages:
   - `✓ Firebase initialized successfully` — Good! Firebase is loading
   - `✗ Firebase initialization error` — Firebase config problem (check credentials)
   - `📝 Starting sign up process` or `🔐 Starting sign in process` — Auth attempt in progress
   - `✗ Firebase Auth Error: operation-not-allowed` — Email/Password not enabled in Firebase Console

### Step 2: Check Network Errors
1. In same Developer Tools, go to **Network** tab
2. Try to sign up/login
3. Look for requests to:
   - `identitytoolkit.googleapis.com` — Should return 200 OK
   - `firebaseio.com` — Firestore requests should return 200 OK
4. If you see **403 Forbidden** or **401 Unauthorized**:
   - Problem: Firestore security rules are blocking access
   - Fix: See "Firestore Security Rules" section below

### Step 3: Check for Specific Error Codes
Look in the Console for error patterns:

| Error Pattern | Cause | Solution |
|--------------|-------|----------|
| `operation-not-allowed` | Email/Password auth disabled | Go to Firebase Console → Auth → Sign-in methods → Enable Email/Password |
| `Permission denied` | Firestore rules too strict | Go to Firestore → Rules → Set to `allow read, write: if true;` |
| `CORS error` or 403 | Localhost not authorized | Go to Auth → Settings → Add `localhost:8080` to Authorized domains |
| `auth-domain-config-required` | Wrong credentials in main.dart | Copy exact credentials from Firebase Console → Project Settings |
| `project_not_found` | Wrong project ID | Verify project ID in main.dart matches Firebase Console |

---

## 🔑 Your Firebase Credentials Reference

**What should be in your main.dart:**

```dart
FirebaseOptions(
  apiKey: "AIzaSyAnCCNnyGDjuHbGWwLeV__5InYN089zEu4",
  authDomain: "celebrityhousing-be150.firebaseapp.com",
  projectId: "celebrityhousing-be150",
  storageBucket: "celebrityhousing-be150.firebasestorage.app",
  messagingSenderId: "936995936507",
  appId: "1:936995936507:web:363e4d3d412ef2b441785e",
)
```

**How to verify these match Firebase Console:**
1. Go to Firebase Console → **Project Settings** (gear icon)
2. Scroll to "Your apps" section
3. Click on your **Web app** (should show a `</>` icon)
4. Compare each field with your main.dart

---

## 🚀 Quick Fixes (In Order of Likelihood)

### Fix #1: Enable Email/Password Authentication
1. Firebase Console → **Build** (left menu) → **Authentication**
2. Click **Get Started** (if you see it)
3. Under **Sign-in method** tab, click **Email/Password**
4. Toggle the **Enable** switch to **ON** (blue)
5. Click **Save**

**Test it:** Try signing up in your app. Check console for `✓ User created` message.

### Fix #2: Add Localhost to Authorized Domains
1. Firebase Console → **Authentication** → **Settings** tab
2. Scroll to **Authorized domains**
3. Click **Add domain**
4. Enter: `localhost:8080`
5. Click **Add**
6. Repeat for:
   - `127.0.0.1:8080`
   - `localhost:3000` (if using different port)
   - `127.0.0.1:3000`
7. Hard refresh your browser: `Ctrl+Shift+R`

### Fix #3: Fix Firestore Security Rules
1. Firebase Console → **Firestore Database** → **Rules** tab
2. Replace everything with:
   ```firestore
   rules_version = '2';
   
   service cloud.firestore {
     match /databases/{database}/documents {
       allow read, write: if true;
     }
   }
   ```
3. Click **Publish**
4. You should see "Rules updated" confirmation

**Test it:** Try signing up. Check console for `✓ User data saved to Firestore` message.

### Fix #4: Create Firestore Database (if it doesn't exist)
1. Firebase Console → **Build** → **Firestore Database**
2. Click **Create database**
3. Select **Start in test mode** (for development)
4. Choose your region (e.g., `us-central1`)
5. Click **Enable**

**Verification:** You should now see your **Firestore** page with an empty database.

### Fix #5: Clear Cache & Restart
1. Browser: `Ctrl+Shift+Delete` → Clear all → **Clear data**
2. Flutter app: Stop the current `flutter run` process
3. Run again: `flutter run -d chrome` in frontend directory
4. Try sign up/login again

---

## 📊 Testing Checklist (Use This Before Asking for Help)

- [ ] Opened `F12` → **Console** tab in browser
- [ ] See `✓ Firebase initialized successfully` message
- [ ] No red errors about credentials
- [ ] Email/Password **ENABLED** in Firebase Auth
- [ ] Localhost domains added to Authorized domains
- [ ] Firestore rules set to `allow read, write: if true;`
- [ ] Tried hard refresh: `Ctrl+Shift+R`
- [ ] Firestore Database shows "Test mode" badge

If all checked, **paste the exact error message from the Console tab here**, and we can debug further!

---

## 🆘 Advanced Debugging (If Basic Steps Don't Work)

1. **Copy the EXACT error from console**: Paste it in browser console
2. **Check Firebase emulator logs** (if using emulator):
   - This would show lower-level errors
3. **Verify API key permissions**:
   - Firebase Console → Settings → Service Accounts
   - Check if API restrictions are set (should be "None" for development)
4. **Test with curl** (check network connectivity):
   ```
   curl -X POST "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=YOUR_API_KEY"
   ```
   (Replace YOUR_API_KEY with your actual key)

---

## 📝 Debugging Output You'll See

**Successful Sign Up:**
```
📝 Starting sign up process for: user@example.com
✓ User created: abc123xyz...
💾 Saving user data to Firestore...
✓ User data saved to Firestore
```

**Successful Sign In:**
```
🔐 Starting sign in process for: user@example.com
✓ User signed in: abc123xyz...
```

**Common Errors:**
```
✗ Firebase Auth Error: operation-not-allowed - OPERATION_NOT_ALLOWED
✗ Firebase Auth Error: auth-domain-config-required - Configuration not found
✗ Firebase Error: Permission denied - PERMISSION_DENIED
```

If you see errors, note the code (like `operation-not-allowed`) and check the table above!
