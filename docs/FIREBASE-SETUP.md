# Firebase setup

FitLog signs people in with Google and keeps each person’s log in Cloud Firestore. You set this up once, on the free Spark plan, with no card. Nothing here is committed to the repo: the values you collect go only in `Config/Personal.xcconfig`, which git ignores. Sections 1 to 7 give the first three values (sign-in and sync); section 8 gives two more (meal writing).

You need a Google account and the Xcode project building on your iPhone already (see `README.md`). Your bundle ID is the `PRODUCT_BUNDLE_IDENTIFIER` you chose in `Config/Personal.xcconfig`. You can also find it in Xcode: select the FitLog target, General tab, Identity. Wherever this guide says "your bundle ID", use that exact value.

Names such as `your-project-id` below are placeholders. Never paste a real project ID, key or client ID into a file that is committed.

## 1. Create a Firebase project

1. Open <https://console.firebase.google.com> and sign in.
2. Choose Create a project and give it a name. FitLog doesn’t need Google Analytics, so you can turn it off.
3. Stay on the Spark (free) plan. Don’t add a billing account. Turn down any offer that asks for a card: the Blaze upgrade in Firebase, or the "$300 in credit" free trial banner in Google Cloud. Nothing in this guide needs one.

The project ID is shown under Project settings (the gear icon), General tab, as "Project ID". It looks like `your-project-id`. This is your first value: `FITLOG_FIREBASE_PROJECT_ID`.

## 2. Register the iOS app and turn on Google sign-in

1. In Project settings, General tab, choose Add app and pick iOS.
2. Enter your bundle ID. The nickname and App Store ID are optional. Skip the `GoogleService-Info.plist` download and the SDK steps, and don’t add that file to the project: FitLog uses Firebase AI Logic (see section 8), configured from the values in `Config/Personal.xcconfig`, so it needs no `GoogleService-Info.plist`.
3. Open Authentication (under Build, or Security in newer consoles), then Get started. Under Sign-in method, choose Google and enable it. Pick a support email and save.
4. Open <https://console.cloud.google.com/apis/credentials> and pick the same project in the project picker at the top. Firebase projects are Google Cloud projects with the same ID. The Firebase console’s Project settings doesn’t show the client ID.
5. Under OAuth 2.0 Client IDs, open the iOS client, named like "iOS client for <your bundle ID> (auto created by Google Service)", and copy its client ID. It looks like `123456789-abcdefg.apps.googleusercontent.com`. This is your second value: `FITLOG_GOOGLE_CLIENT_ID`.

Use the iOS client, not the "Web client (auto created by Google Service)". The app comes back from Google’s sign-in sheet through an address built from the client ID, and Google allows that only for iOS clients. Leave the web client in place; Firebase uses it. If there’s no iOS client, choose Create credentials, then OAuth client ID, type iOS, and enter your bundle ID.

## 3. Set the Google sign-in audience

1. In Google Cloud, with the same project, open APIs & Services, then OAuth consent screen. It opens Google Auth Platform, with Branding, Audience, Clients and Data Access on the left.
2. Audience: the user type is External and the publishing status is Testing. If it says In production, choose Back to testing.
3. Audience, Test users: choose Add users and add your own Google account.
4. Data Access: leave it empty. FitLog asks only for `openid`, `email` and `profile`, which are basic sign-in scopes that need no listing. Don’t add others.
5. Branding (optional): set the app name to FitLog, so Google’s sheet shows it instead of the project number. Don’t upload a logo: a logo makes Google review the app.

While the status is Testing, Google’s sheet shows "Google hasn’t verified this app". That’s expected: choose Continue.

### Adding a tester

While the status is Testing, only listed test users can sign in. To let someone else use the app, open the same screen, go to Audience, then Test users, choose Add users and enter their Google email address. They can sign in straight away. Remove them the same way. Testing mode allows up to 100 test users.

A build for a tester’s iPhone needs only the signing values and the five Firebase values in `Config/Personal.xcconfig` (the three from sections 1 to 7 and the two from section 8). There are no plan numbers to blank: the app no longer reads any from the build, and each person sets their own plan after signing in.

## 4. Create the Firestore database

1. In the Firebase console, open Firestore (under Build, or Databases & Storage in newer consoles), then Create database. Pick Firestore, not Realtime Database or SQL Connect.
2. If it asks for an edition, choose Standard.
3. Keep the `(default)` database ID.
4. Choose a location near you. You can’t change it later.
5. Choose production mode. The rules in the next step open it up only to signed-in owners of their own data.

Don’t start a collection: the app creates its own data at the first sign-in. You can close the "Configure App Check" banner. FitLog uses App Check only for meal writing (section 8); the rules protect the data.

## 5. Paste the security rules

1. In Firestore Database, open the Rules tab.
2. Replace everything with the contents of `firebase/firestore.rules` from this repo and choose Publish.

### Check the rules

1. In the Rules tab, open Rules Playground: the bar at the bottom left of the editor. The Develop & Test button is about Firebase’s emulators, which you don’t need.
2. Set the simulation type to get, the location to `/users/some-other-uid` and turn on Authenticated, with the provider Google and a Firebase UID of `my-own-uid`.
3. Run it. The result must be Denied. A read of `/users/my-own-uid` with the same settings must be Allowed.

If the first read is allowed, the rules weren’t published as written. Paste them again.

## 6. Restrict the API key

1. In Google Cloud, open APIs & Services, then Credentials. Under API Keys, open "iOS key (auto created by Firebase)". Leave the other keys, such as the Browser key, alone: Firebase uses them.
2. Under Application restrictions, choose iOS apps and add your bundle ID, if it isn’t listed already.
3. Under API restrictions, choose Restrict key. Firebase may have allowed about 25 APIs. Narrow the list to only these five: Identity Toolkit API, Token Service API, Cloud Firestore API (not Cloud Datastore API), Firebase AI Logic API and Firebase App Check API (both used for meal writing, section 8).
4. Save. Restrictions can take a few minutes to apply.

Choose Show key and copy its value, which starts with `AIza`. This is your third value: `FITLOG_FIREBASE_API_KEY`.

The key goes inside the app, so it isn’t secret. The restrictions stop anyone who copies it from using it for other APIs, and the security rules are what keep each person’s data private.

## 7. Put the three values in your personal config

Open `Config/Personal.xcconfig` (copy `Config/Personal.example.xcconfig` if you don’t have one) and fill in:

```
FITLOG_FIREBASE_API_KEY = <your API key>
FITLOG_FIREBASE_PROJECT_ID = your-project-id
FITLOG_GOOGLE_CLIENT_ID = <your client ID>.apps.googleusercontent.com
```

Keep these only in that file. It is git-ignored; the repo is public. Then run `xcodegen generate` and build again. Without the values, the app still builds and opens on the sign-in screen with "Sign-in isn’t set up in this build."

Keep the same bundle ID and team when you rebuild, or the phone treats it as a new app with no data.

## 8. Turn on meal writing (Firebase AI Logic)

Meals are written by Google’s Gemini models through Firebase AI Logic. Without the two values below, the app still builds and works, and meals show "Meal writing isn’t set up in this build."

1. In the Firebase console, open AI Logic (under AI services) and choose Get started. Pick the Gemini Developer API, and don’t link a billing account. Skip any screen that offers `GoogleService-Info.plist` or SDK steps: the app reads its values from the build. Leave the Gemini API key the workflow creates alone.
2. In Google Cloud, open APIs & Services, then Credentials, then the same iOS key as in section 6. Under API restrictions, make sure "Firebase AI Logic API" and "Firebase App Check API" are both in the list, so it holds five. Don’t add the Gemini Developer API (Generative Language API): Firebase calls it for you. Save.
3. Copy two more values:
   - The App ID: Project settings, General tab, Your apps, the iOS app, "App ID". It looks like `1:123456789:ios:abc123`. This is your fourth value: `FITLOG_FIREBASE_APP_ID`.
   - The project number: Project settings, General tab, "Project number". It is digits only. This is your fifth value: `FITLOG_FIREBASE_SENDER_ID`.
4. Add both to `Config/Personal.xcconfig`, next to the first three:

```
FITLOG_FIREBASE_APP_ID = 1:123456789:ios:abc123
FITLOG_FIREBASE_SENDER_ID = 123456789
```

   Those two lines show made-up values. Keep your real ones only in that git-ignored file. Then run `xcodegen generate` and build again.

### App Check: register each device

Firebase enforces App Check for AI Logic: a request without a valid App Check token is refused. A project can switch that off only until January 21, 2027. A free Personal Team can’t use App Attest, so FitLog uses App Check’s debug provider: each device makes its own debug token, keeps it, and sends it with every meal request. You add each device’s token in the console once.

5. Install the build on the device (and on the simulator, if you use it).
6. Open Account. The Meal writing card says "This phone isn’t registered for meal writing yet." Tap "Copy this phone’s token".
7. In the Firebase console, open Security, then App Check, then the Apps tab. On your iOS app’s menu, choose "Manage debug tokens", add a token, paste it, and name it after the device. If the console asks you to register the app first, register it with App Attest: Firebase needs only your team ID for that, and the app never uses it.
8. Back in the app, tap "Check again". The card says "This phone can write meals." If it still says the phone isn’t registered, check step 2 (Firebase App Check API on the iOS key; without it every check is refused), wait a few minutes for the key change to reach Google, and tap "Check again".
9. Leave App Check enforced for Firebase AI Logic (Security, App Check, APIs tab).

Notes:

- The token never goes in the repo, the config or the build. The device keeps it, and it survives signing out and switching accounts. Deleting the app makes a new token: add it, and remove the old one from Manage debug tokens. Rebuilding over the app keeps it.
- A debug token is a shared secret, not proof from the device: anyone who copied it could use the project’s free Gemini allowance until you remove it from Manage debug tokens. No money is at risk, because the project has no billing account. The app sets Firebase’s log level to errors only, so the SDK doesn’t print the token in the device log.
- On the free tier, Google may use what the app sends to improve its products. The Food screen says so.
- The five values are read from the build (`Config/Info.plist`), not from `GoogleService-Info.plist`.

## Notes

- The app’s owner can read every user’s log in the Firebase console. The sign-in screen says so.
- The Spark plan has daily limits that a handful of people logging one day at a time won’t come near.
