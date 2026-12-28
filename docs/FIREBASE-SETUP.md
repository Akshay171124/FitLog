# Firebase setup

FitLog signs people in with Google and keeps each person’s log in Cloud Firestore. You set this up once, on the free Spark plan, with no card. Nothing here is committed to the repo: the three values you collect go only in `Config/Personal.xcconfig`, which git ignores.

You need a Google account and the Xcode project building on your iPhone already (see `README.md`). Your bundle ID is the `PRODUCT_BUNDLE_IDENTIFIER` you chose in `Config/Personal.xcconfig`. You can also find it in Xcode: select the FitLog target, General tab, Identity. Wherever this guide says "your bundle ID", use that exact value.

Names such as `your-project-id` below are placeholders. Never paste a real project ID, key or client ID into a file that is committed.

## 1. Create a Firebase project

1. Open <https://console.firebase.google.com> and sign in.
2. Choose Create a project and give it a name. FitLog doesn’t need Google Analytics, so you can turn it off.
3. Stay on the Spark (free) plan. Don’t add a billing account.

The project ID is shown under Project settings (the gear icon), General tab, as "Project ID". It looks like `your-project-id`. This is your first value: `FITLOG_FIREBASE_PROJECT_ID`.

## 2. Register the iOS app and turn on Google sign-in

1. In Project settings, General tab, choose Add app and pick iOS.
2. Enter your bundle ID. The nickname and App Store ID are optional. You can skip the config file download and the SDK steps: FitLog uses no Firebase SDK.
3. Open Build, then Authentication, then Get started. Under Sign-in method, choose Google and enable it. Pick a support email and save.
4. Open Project settings again and find your iOS app. Its Google client ID looks like `123456789-abcdefg.apps.googleusercontent.com`. This is your second value: `FITLOG_GOOGLE_CLIENT_ID`.

If the client ID isn’t shown, create one in Google Cloud: open <https://console.cloud.google.com/apis/credentials> with the same project selected, choose Create credentials, then OAuth client ID, type iOS, and enter your bundle ID. Copy the client ID it gives you.

## 3. Set the Google sign-in audience

1. In Google Cloud, with the same project, open APIs & Services, then OAuth consent screen (also called Google Auth Platform).
2. Set the audience to External and leave the publishing status on Testing.
3. Under scopes, keep only `openid`, `email` and `profile`.
4. Under Test users, add your own Google account.

### Adding a tester

While the status is Testing, only listed test users can sign in. To let someone else use the app, open the same screen, go to Audience, then Test users, choose Add users and enter their Google email address. They can sign in straight away. Remove them the same way. Testing mode allows up to 100 test users.

**Your plan numbers go into every build you make.** The eight plan keys in `Config/Personal.xcconfig` (`FITLOG_KCAL`, `FITLOG_PROTEIN`, `FITLOG_CARBS`, `FITLOG_FAT`, `FITLOG_GOAL_WEIGHT`, `FITLOG_DIET_BREAK_KCAL`, `FITLOG_REDUCED_KCAL` and `FITLOG_REDUCED_KCAL_WEIGHT`) are copied into the app and prefill a new account’s Your plan screen. So before you build for a tester’s iPhone, leave all eight empty in `Config/Personal.xcconfig` (keep the three Firebase values), then run `xcodegen generate` and build. The tester’s plan screen then starts from neutral placeholders. Once your own plan is saved in your account, the empty keys don’t change it; put them back afterwards if you want them as your prefill. Better still, have testers wait for part 2, which asks each person setup questions and removes the build prefill.

## 4. Create the Firestore database

1. In the Firebase console, open Build, then Firestore Database, then Create database.
2. Keep the `(default)` database ID.
3. Choose a location near you. You can’t change it later.
4. Choose production mode. The rules in the next step open it up only to signed-in owners of their own data.

## 5. Paste the security rules

1. In Firestore Database, open the Rules tab.
2. Replace everything with the contents of `firebase/firestore.rules` from this repo and choose Publish.

### Check the rules

1. In the Rules tab, open Rules Playground.
2. Set the simulation type to get, the location to `/users/some-other-uid` and turn on Authenticated, with the provider Google and a Firebase UID of `my-own-uid`.
3. Run it. The result must be Denied. A read of `/users/my-own-uid` with the same settings must be Allowed.

If the first read is allowed, the rules weren’t published as written. Paste them again.

## 6. Restrict the API key

1. In Google Cloud, open APIs & Services, then Credentials, and find the key your Firebase project created (often named "Browser key" or "iOS key").
2. Under Application restrictions, choose iOS apps and add your bundle ID.
3. Under API restrictions, choose Restrict key and allow only: Identity Toolkit API, Token Service API and Cloud Firestore API.
4. Save. Restrictions can take a few minutes to apply.

Copy the key’s value. This is your third value: `FITLOG_FIREBASE_API_KEY`.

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
