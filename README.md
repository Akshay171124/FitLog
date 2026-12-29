# FitLog for iPhone

Your daily food and training log as a native iPhone app. It follows the same plan as the web tracker: three meals with preset options, extras, the 4-day upper and lower split with sets that change by phase, cardio, steps, water, sleep, weight and notes, plus a Progress tab with your weight trend and weekly averages.

The FitLog folder holds the app’s Swift files, in subfolders for the account, network and sync code. You need a Mac with Xcode and your iPhone.

Working with Claude Code? Open this folder in it. `CLAUDE.md` has the build commands and rules for changes, and `docs/PROJECT.md` has the full plan, features and data format. With XcodeGen installed, `xcodegen generate` builds the Xcode project from `project.yml`, so you can skip step 1 to 4 below.

## Set it up (about 10 minutes)

1. In Xcode, choose File › New › Project › iOS › App, then:
   - Product Name: FitLog
   - Interface: SwiftUI
   - Language: Swift
   - Storage: None
2. In the project navigator, delete the ContentView.swift and FitLogApp.swift files Xcode made (choose Move to Trash).
3. Drag all the .swift files from this download's FitLog folder (keep the Account, Net and Sync subfolders) into the FitLog folder in the navigator. Turn on "Copy items if needed" and make sure the FitLog target is checked. The FitLogTests folder is only needed for unit tests; leave it out here. Then open the Assets.xcassets Xcode made, delete its AppIcon and drag in the AppIcon.appiconset folder from this download's FitLog/Assets.xcassets instead.
4. Select the project, then the FitLog target:
   - General › Minimum Deployments: iOS 17.0 or later.
   - Signing & Capabilities: turn on "Automatically manage signing", pick your Personal Team (your Apple ID) and set a unique Bundle Identifier, such as com.yourname.fitlog. With XcodeGen, put both in `Config/Personal.xcconfig` instead (copy `Config/Personal.example.xcconfig`); git ignores it.
5. Connect your iPhone with a cable and tap Trust on the phone. Turn on Settings › Privacy & Security › Developer Mode and restart when asked. (The switch shows up after the iPhone has been connected to Xcode.)
6. In Xcode, choose your iPhone as the run destination and press Run (⌘R).
7. The first time, iOS blocks the app because the developer isn't trusted yet. Go to Settings › General › VPN & Device Management, tap your Apple ID, then tap Trust. Open FitLog again.

## Sign-in setup

The app signs in with Google and keeps a copy of your log in your own Firebase account. Setting that up is a one-time job in the Firebase and Google consoles: follow `docs/FIREBASE-SETUP.md`, then put the three values it gives you in `Config/Personal.xcconfig`. Without them the app builds and runs, but shows "Sign-in isn’t set up in this build."

## Every 7 days

With a free Apple account the app stops opening after 7 days. Connect your iPhone and press Run again. Your log is kept as long as you don't delete the app and you keep the same bundle identifier and team.

After the first install with a cable, Xcode can usually install over Wi-Fi when your Mac and iPhone are on the same network. If your iPhone doesn't show up, check Window › Devices and Simulators.

## Backups

Your log is saved on the iPhone first and copied to your account when there is a connection. In the Progress tab, Export backup saves a JSON file you can keep in Files, AirDrop to your Mac or email to yourself. Restore from backup brings it back. Export one before deleting the app or moving to a new phone.

You can also upload a backup to Claude for a progress review.

## Changing the plan

Meal options, quick extras and the workout split are in Plan.swift. Your calorie and macro targets and goal weight are not set in the code. The setup questions build them for each account, and Adjust numbers (Account, Your plan) changes them later. Each plan starts on a Monday picked during setup, and plan weeks run Monday to Sunday from that start.

## If Xcode shows errors

Copy the error messages and paste them to Claude.

## Credits

Exercise data by [RepDB (repdb.co)](https://repdb.co). The pictures in the how-to guides load from RepDB’s site, so they need a connection; everything else works offline.
