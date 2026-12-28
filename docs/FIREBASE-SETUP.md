# Firebase setup

FitLog signs people in with Google and keeps each person’s log in Cloud Firestore. You set this up once, on the free Spark plan, with no card. Nothing here is committed to the repo: the three values you collect go only in `Config/Personal.xcconfig`, which git ignores.

You need a Google account and the Xcode project building on your iPhone already (see `README.md`). Your bundle ID is the `PRODUCT_BUNDLE_IDENTIFIER` you chose in `Config/Personal.xcconfig`. You can also find it in Xcode: select the FitLog target, General tab, Identity. Wherever this guide says "your bundle ID", use that exact value.

Names such as `your-project-id` below are placeholders. Never paste a real project ID, key or client ID into a file that is committed.

## 1. Create a Firebase project

1. Open <https://console.firebase.google.com> and sign in.
2. Choose Create a project and give it a name. FitLog doesn’t need Google Analytics, so you can turn it off.
3. Stay on the Spark (free) plan. Don’t add a billing account. Turn down any offer that asks for a card: the Blaze upgrade in Firebase, or the "$300 in credit" free trial banner in Google Cloud. Nothing in this guide needs one.

The project ID is shown under Project settings (the gear icon), General tab, as "Project ID". It looks like `your-project-id`. This is your first value: `FITLOG_FIREBASE_PROJECT_ID`.

## 2. Register the iOS app and turn on Google sign-in

1. In Project settings, General tab, choose Add app and pick iOS.
2. Enter your bundle ID. The nickname and App Store ID are optional. Skip the `GoogleService-Info.plist` download and the SDK steps, and don’t add that file to the project: FitLog uses no Firebase SDK.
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

**Your plan numbers go into every build you make.** The eight plan keys in `Config/Personal.xcconfig` (`FITLOG_KCAL`, `FITLOG_PROTEIN`, `FITLOG_CARBS`, `FITLOG_FAT`, `FITLOG_GOAL_WEIGHT`, `FITLOG_DIET_BREAK_KCAL`, `FITLOG_REDUCED_KCAL` and `FITLOG_REDUCED_KCAL_WEIGHT`) are copied into the app and prefill a new account’s Your plan screen. So before you build for a tester’s iPhone, leave all eight empty in `Config/Personal.xcconfig` (keep the three Firebase values), then run `xcodegen generate` and build. The tester’s plan screen then starts from neutral placeholders. Once your own plan is saved in your account, the empty keys don’t change it; put them back afterwards if you want them as your prefill. Better still, have testers wait for part 2, which asks each person setup questions and removes the build prefill.

## 4. Create the Firestore database

1. In the Firebase console, open Firestore (under Build, or Databases & Storage in newer consoles), then Create database. Pick Firestore, not Realtime Database or SQL Connect.
2. If it asks for an edition, choose Standard.
3. Keep the `(default)` database ID.
4. Choose a location near you. You can’t change it later.
5. Choose production mode. The rules in the next step open it up only to signed-in owners of their own data.

Don’t start a collection: the app creates its own data at the first sign-in. You can close the "Configure App Check" banner. FitLog doesn’t use App Check; the rules protect the data.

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
3. Under API restrictions, choose Restrict key. Firebase may have allowed about 25 APIs. Narrow the list to only these three: Identity Toolkit API, Token Service API and Cloud Firestore API (not Cloud Datastore API).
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

## Notes

- The app’s owner can read every user’s log in the Firebase console. The sign-in screen says so.
- The Spark plan has daily limits that a handful of people logging one day at a time won’t come near.
