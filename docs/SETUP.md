# Setting up FitLog

FitLog is a personal app: you build it with Xcode and install it on your own iPhone with a free Apple ID. It isn’t on the App Store. You need a Mac with Xcode, and an iPhone on iOS 17 or later.

## Build it with XcodeGen (about 10 minutes)

The Xcode project isn’t in the repo. XcodeGen makes it from `project.yml`.

1. Install XcodeGen once: `brew install xcodegen`.
2. Copy `Config/Personal.example.xcconfig` to `Config/Personal.xcconfig` and fill in:
   - `DEVELOPMENT_TEAM`: your Personal Team ID (Xcode › Settings › Accounts).
   - `PRODUCT_BUNDLE_IDENTIFIER`: a unique ID such as `com.yourname.fitlog`. Choose it once and keep it: a new ID installs a new, empty app.

   Git ignores this file, so your values stay out of the repo. Leave the Firebase lines empty for now (see [Sign-in and meal writing](#sign-in-and-meal-writing)).
3. Run `xcodegen generate` in the repo folder, then `open FitLog.xcodeproj`.
4. Connect your iPhone with a cable and tap Trust on the phone. Turn on Settings › Privacy & Security › Developer Mode and restart when asked. (The switch shows up after the iPhone has been connected to Xcode.)
5. In Xcode, choose your iPhone as the run destination and press Run (⌘R).
6. The first time, iOS blocks the app because the developer isn’t trusted yet. Go to Settings › General › VPN & Device Management, tap your Apple ID, then tap Trust. Open FitLog again.

Run `xcodegen generate` again whenever `project.yml` changes or files are added. Don’t set signing in Xcode itself: the next `xcodegen generate` throws it away.

## Without XcodeGen

If XcodeGen won’t run, you can build the project by hand:

1. In Xcode, choose File › New › Project › iOS › App, with Product Name FitLog, Interface SwiftUI, Language Swift and Storage None. Save it outside the repo folder.
2. Delete the `ContentView.swift`, `FitLogApp.swift` and `Assets.xcassets` that Xcode made (Move to Trash). The repo’s `FitLog` folder brings its own `Assets.xcassets`, with the app icon.
3. Copy the repo’s `Config` folder into the new project’s folder, next to `FitLog.xcodeproj`, and make `Config/Personal.xcconfig` there as in step 2 of the XcodeGen route.
4. Drag the whole `FitLog` folder from the repo into the project, with all its subfolders. Turn on "Copy items if needed" and check the FitLog target. Leave out `FitLogTests` unless you want the unit tests. Then drag in `Config/FitLog.xcconfig` from the copied folder, with no target checked.
5. Add the package `https://github.com/firebase/firebase-ios-sdk` at exactly 13.3.0, with the products FirebaseAILogic and FirebaseAppCheck, to the FitLog target.
6. Select the FitLog target: set Minimum Deployments to iOS 17.0, choose `Config/FitLog.xcconfig` as the configuration file for Debug and Release, and set the Info.plist File build setting to `Config/Info.plist`. In Build Settings, select Product Bundle Identifier and Development Team and press Delete, so the values in `Config/Personal.xcconfig` apply.
7. Carry on from step 4 of the XcodeGen route.

## Sign-in and meal writing

The app signs in with Google and keeps a copy of your log in your own Firebase account. Meals are written by Gemini through Firebase AI Logic. Setting that up is a one-time job in the Firebase and Google consoles: follow [FIREBASE-SETUP.md](FIREBASE-SETUP.md). It gives you five values for `Config/Personal.xcconfig`:

- `FITLOG_FIREBASE_API_KEY`, `FITLOG_FIREBASE_PROJECT_ID` and `FITLOG_GOOGLE_CLIENT_ID` for sign-in and sync;
- `FITLOG_FIREBASE_APP_ID` and `FITLOG_FIREBASE_SENDER_ID` for meal writing.

Run `xcodegen generate` after adding them. Without the first three the app builds and runs, but stops at the sign-in screen with "Sign-in isn’t set up in this build." (To look around anyway, run it in the simulator with the launch argument `-FitLogDemo YES`, which opens the made-up person from the screenshots.) Without the last two, everything works except meal writing, which says "Meal writing isn’t set up in this build."

Meal writing also needs App Check: each iPhone makes its own debug token, and you register it in the Firebase console. The Account screen’s Meal writing card says whether it’s registered and copies the token for you. FIREBASE-SETUP.md section 8 has the steps.

## Every 7 days

With a free Apple ID the app stops opening after 7 days. Connect your iPhone and press Run again. Your log is kept as long as you don’t delete the app and you keep the same bundle identifier and team.

After the first install with a cable, Xcode can usually install over Wi-Fi when your Mac and iPhone are on the same network. If your iPhone doesn’t show up, check Window › Devices and Simulators.

## Backups

Your log is saved on the iPhone first and copied to your account when there is a connection. In the Progress tab, Export backup saves a JSON file you can keep in Files, AirDrop to your Mac or email to yourself. Restore from backup brings it back. Export one before deleting the app or moving to a new phone.

You can also upload a backup to Claude for a progress review.

## Changing the plan

Your calorie and macro targets, goal weight and training week aren’t set in the code. The setup questions after your first sign-in build them for your account. On the Account screen, Your plan has Adjust numbers, Change training, Change food and Start a new plan. Each plan starts on a Monday, and plan weeks run Monday to Sunday from that start.

## Redoing the README screenshots

The screenshots in `docs/screenshots/` come from demo mode, which loads a made-up person in Debug builds only. To take them again after changing a screen, run:

```bash
scripts/demo-screenshots.sh
```

It needs Xcode (with its iPhone 18 Pro simulator) and XcodeGen, and makes the Xcode project fresh each run. It makes its own simulator named "FitLog Demo" the first time, never touches any other simulator, and shuts that one down at the end if it started it. The new screenshots replace the old ones only when all 12 were taken. Look at every one before committing them.

## If Xcode shows errors

Copy the error messages and paste them to Claude. `CLAUDE.md` has the build commands and the rules for changes.
