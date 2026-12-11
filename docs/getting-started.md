# Getting started

This guide takes you from a fresh clone to a first rule that sounds for the notifications you care about and stays quiet for the rest. It is written for a Mac user who is comfortable in Terminal, often someone on call, and does not need to know Swift.

SignalLadder 1.3.0 is a signed and notarised download on [the Releases page](https://github.com/JWhite212/SignalLadder/releases/latest). If you downloaded it, open the DMG, drag SignalLadder to Applications, open it from there, and go on to [the Setup Guide](#the-setup-guide). Homebrew installs the same download: `brew install --cask jwhite212/signalladder/signalladder`, and then you open SignalLadder from Applications. This guide builds the app from source, which stays free and lets you read what you run. The build itself is quick. The step that takes thought is the first one: a code-signing identity, which macOS needs before it will keep SignalLadder's permission from one build to the next.

By the end you will have:

- SignalLadder running from **/Applications**, with the two permissions it needs.
- On a new install, [the Setup Guide](#the-setup-guide), a window that goes through the steps below in one place and asks for nothing until you press a button. It is built and its decisions are tested, and it has been seen in the app in part, on a Mac that was already set up.
- A look at what your apps really send, in the Inspector.
- One rule, proven against real notifications before you trust it to make a sound.
- The source app's own sound switched off, so your rule is its only voice.
- A check that Do Not Disturb and Focus modes are not hiding notifications from SignalLadder.
- If you are on call, [on-call mode](#on-call-mode) switched on for the hours you must be reached, and [Launch at login](#keep-it-running) switched on in Settings, which asks macOS to start SignalLadder when you log in, so that a restart does not leave you with nothing watching. That macOS then starts it was seen once, on 2026-10-05, on macOS 26.7.1.
- If meetings are where you would miss a page, [a snooze](#snooze-for-a-meeting) for the rules you choose to quiet, which never holds a rule that runs a Shortcut and never touches an alert that is already escalating. It is built and its decisions are tested, and it has been seen in the app in part: running with no rule ticked, and holding one match of the live check's own test rule. A rule of a real shift has not been seen held.
- If a rule can match many times in a minute, [one escalation for the burst](#a-burst-of-matches): one panel row, one count, one ladder and one phone page, and not one for each match. It is built and its decisions are tested, and it has been seen in the app in part: five test banners of the live check's own were counted as one escalation. A real burst has not been seen.

## What you need

- **An Apple silicon Mac running macOS 14 Sonoma or later.** SignalLadder is built for Apple silicon only: there is no Intel or universal build, and an Intel Mac is not supported. It declares macOS 14 as its minimum, but it is developed and tested on macOS 26. Every live check ran on one Apple silicon Mac: those up to 2026-10-05 on macOS 26 (26.7 or 26.7.1), and the Setup Guide's sighting on 2026-10-12 and the live check script's runs on 2026-10-13 on macOS 27.2. Nothing built since 2026-10-06 has been seen on macOS 14, 15 or 26, and macOS 14 and 15 are supported targets that have not yet been verified at all. This guide uses macOS 26's wording for System Settings; earlier versions name some switches differently.
- **Xcode, or the Xcode command-line tools, with a Swift 6 toolchain.** The project is built with a recent Xcode and does not promise a specific minimum version. Run `swift --version` to see what you have. If the command is not found, `xcode-select --install` installs the command-line tools. SignalLadder has no third-party dependencies, so building it fetches no packages.
- **git.** It comes with the command-line tools.
- **A code-signing identity.** The next section explains why, and how to find one.

### The signing identity

SignalLadder reads notifications through macOS Accessibility, and macOS ties that permission to the app's code signature. An ad-hoc signature is only a hash of one build's code, so it is different every time you build. macOS would see each rebuild as a new app and forget the grant, and you would have to grant Accessibility again after every build. A signature made with a real identity stays the same from build to build, so the grant survives.

So [`Scripts/make-app.sh`](../Scripts/make-app.sh) refuses ad-hoc signing. It also refuses an identity given by name. It accepts only the identity's 40-character SHA-1 hash, and it stops with an error rather than build an app that would lose its permission a build later.

To find your identity:

```sh
security find-identity -v -p codesigning
```

The output looks like this, with your own hash and name:

```
  1) 0123456789ABCDEF0123456789ABCDEF01234567 "Apple Development: Your Name (TEAMID1234)"
     1 valid identities found
```

Copy the 40-character hexadecimal string at the start of the line, not the name in quotes. You will pass it to the build as `SIGNALLADDER_IDENTITY`.

If the command reports `0 valid identities found`, make one. In Xcode, open **Settings › Accounts**, sign in with an Apple ID (a free one is enough), choose **Manage Certificates…** and add an **Apple Development** certificate. Then run the command again.

Only Developer ID signing has been tested. A Developer ID Application identity, which comes with a paid Apple Developer Program membership, is what the maintainer builds with. An Apple Development certificate should work, because the script asks only for a stable signature, but nobody has confirmed it yet. If you try one and macOS forgets the Accessibility grant after a rebuild, please [open an issue](https://github.com/JWhite212/SignalLadder/issues/new/choose).

## Build the app

1. Clone the repository:

   ```sh
   git clone https://github.com/JWhite212/SignalLadder.git
   cd SignalLadder
   ```

2. Optionally, run the tests:

   ```sh
   swift test
   ```

   This needs no signing identity. The audio tests render offline, so nothing plays. Some speech tests skip themselves on a Mac that lacks particular voices, and a skip is not a failure. A Mac with no audio output device can fail one output-state test.

3. Build, sign and assemble the app, with your own hash in place of the placeholder:

   ```sh
   SIGNALLADDER_IDENTITY=<your 40-character SHA-1> ./Scripts/make-app.sh release
   ```

   Do not leave the variable out. The script has no default identity, because a hash only works on the Mac whose keychain holds it, so without the variable it stops at once with an error, before it builds anything.

4. Copy the result to Applications and launch that copy. Drag **build/SignalLadder.app** into **/Applications** in Finder, or run:

   ```sh
   cp -R build/SignalLadder.app /Applications/
   ```

### What the script does

1. Builds the `SignalLadder` product with Swift Package Manager.
2. Assembles the app in a staging folder: the executable, `Info.plist` and the app icon (`Resources/AppIcon.icns`), nothing else. The app bundles no audio; it uses the macOS sounds and any files you add.
3. Stamps the staged copy of `Info.plist` with three keys that say which build this is: `SLBuildCommit`, the commit's short hash; `SLBuildDate`, the time of the build in UTC; and `SLBuildModified`, true when the files git tracks had changes that were not committed. They go in before the signature, which seals the file, and the script says what it wrote, as _Stamping the build (…)_. A new file that git does not track yet is not counted as a change, though the build compiles it. Outside a git checkout, in a folder inside another repository, in a checkout with no commit, or when git cannot say whether the files changed, it stamps nothing, says why as _Not stamping the build: …_ and still builds. `Resources/Info.plist` is not changed, so the repository holds no build's details. Settings shows the stamp: see [Updating](#updating).
4. Signs it with your identity, with Hardened Runtime switched on and the bundle identifier from `Resources/Info.plist`.
5. Verifies the signature.
6. Only then replaces `build/SignalLadder.app`. A failure at any step leaves the previous good build where it was.

It ends with `Built build/SignalLadder.app`, followed by a note that it does not read the signature's requirement back, because `codesign -d` has been seen to hang on the maintainer's Mac. The note is informational.

`make-app.sh` deletes and recreates `build/SignalLadder.app` on every build, which is why you run the copy in **/Applications**: an app running from `build/` would have its bundle replaced beneath it, and Launch at login is not offered from `build/` either (see [Keep it running](#keep-it-running)). Because you built the app on this Mac, macOS does not treat it as a download from the internet.

A `release` build asks Apple's timestamp service for a secure timestamp, so it needs an internet connection. If the service is unavailable the build fails rather than produce an app without one, and you run it again. A `debug` build skips the timestamp and is signed the same way in every other respect.

### If the build stops

| You see | It means |
| --- | --- |
| `error: SIGNALLADDER_IDENTITY is not set.` | The script has no default identity. Pass yours as shown above, or add `export SIGNALLADDER_IDENTITY=<your SHA-1>` to your shell profile. |
| `error: SIGNALLADDER_IDENTITY must be the 40-character SHA-1 of a signing identity.` | You passed a name, `-`, or a string of the wrong length. Use the hash. |
| `<hash>: no identity found` | The hash is not in your keychain, often because of a typo. The compile has already finished; fix the hash and run the script again. |
| `A timestamp was expected but was not found` | The timestamp service did not answer during a `release` build. Run it again. |
| `swift: command not found`, or errors about the Swift version | The toolchain is missing or too old. See [What you need](#what-you-need). |

For anything else, see [troubleshooting](troubleshooting.md).

## First launch

Open the app:

```sh
open /Applications/SignalLadder.app
```

On a new install, a window titled SignalLadder Setup Guide opens by itself and goes through the steps below, asking for each permission only when you press its button: see [The Setup Guide](#the-setup-guide). Where the guide does not open, because the Mac already has Accessibility and has not begun the guide, or the guide was finished or closed, SignalLadder asks for both permissions when it starts, as these steps describe.

1. **Find the bell.** SignalLadder lives in the menu bar. It has no Dock icon and no main window. The one window you may see at launch is the Setup Guide, which opens by itself on a new install: see [The Setup Guide](#the-setup-guide). Its app icon is a bell built from ladder rungs. If you cannot see the bell, the menu bar may be full: on a Mac with a notch, items that do not fit are hidden. Open SignalLadder again from the Finder, Spotlight or Launchpad: while it runs, that opens the Setup Guide if setup is not finished, and Settings otherwise.

2. **Accessibility.** SignalLadder asks for Accessibility first. This is how it reads notification banners: it attaches to Notification Centre and reads the text of each banner as macOS draws it. It only reads. It never clicks, dismisses or types, and it looks at Notification Centre only. macOS offers Accessibility as one broad permission and cannot limit an app to a single use, so the limit is in SignalLadder's code, which you can read in [`Sources/NotificationCapture`](../Sources/NotificationCapture). [Privacy](privacy.md) has the detail.

3. **Notifications.** Straight after, it asks to show notifications, and you may see both dialogs together. It asks for alerts only, not sounds or badges. The permission is for one purpose: SignalLadder posts a test banner to itself to prove it can still read banners (see [The self-test banner](#the-self-test-banner)). It is not needed to read your other apps' notifications. If you say no, capture still works, but SignalLadder can no longer prove it, and the health line says so.

4. **Grant Accessibility.** The Accessibility dialog has a button that opens System Settings. If you closed it, click the advice line in the SignalLadder menu, which opens the same place. In **System Settings › Privacy & Security › Accessibility**, switch **SignalLadder** on. macOS may ask you to authenticate.

5. **Open the menu again.** Capture starts within a minute of granting Accessibility, from the check SignalLadder makes every minute until it is granted. It starts at once when you next open the menu, when you answer the Notifications prompt if that comes later, or when you press **Check again** in the Setup Guide, so open the menu once rather than wait. You do not need to relaunch. Starting capture triggers an immediate self-test. Give it a few seconds, then open the menu once more: the top line should read _Working — verified just now_.

If it does not, the line beneath the health line says what to do. [Troubleshooting](troubleshooting.md) covers the cases by symptom.

### What the menu says

Before you grant Accessibility, the top line reads _Checking…_ until you answer the Notifications prompt. After that the bell gets a slash through it, and the menu shows:

- _NOT capturing notifications_.
- A clickable advice line beneath it: _Grant Accessibility to SignalLadder in System Settings — without it no notifications can be read._ Clicking it opens the Accessibility pane.

You also hear a system beep and, if you allowed notifications, see a banner titled _SignalLadder is not capturing_. Each happens once when the state changes, not repeatedly. While you are on call the beep does repeat, for as long as the fault stands: see [On-call mode](#on-call-mode).

After you grant it, the bell returns to normal, and the health line is one of these:

| Health line | Means |
| --- | --- |
| _Checking…_ | No self-test has finished yet. You see this just after launch. |
| _Working — verified just now_, or _Working — verified 3 min ago_ | The last self-test read its own banner back, this long ago. |
| _Unverified — last verified 34 min ago_ | That evidence is older than a self-test cycle plus a minute, counting any time the Mac was asleep. Nothing has been seen to fail; a self-test that should have run has not. |
| _Cannot verify itself_ | Something stops SignalLadder proving it works: Notifications denied, its own banners switched off, a Focus hiding them, or a self-test that failed. A line beneath says what to do. |
| _Could not read some banners_ | Its own self-test passed, but a real notification banner in the last half hour came with no text SignalLadder could read, so no rule could have matched it. The line beneath says what to do, and it clears 30 minutes after the last such banner. |
| _NOT capturing notifications_ | SignalLadder is not reading banners: Accessibility is not granted, it is not attached to Notification Centre, or self-tests keep failing although Notification Centre showed activity while they ran. A line beneath says what to do. |

Below the health line, and below the setup line when there is one (see [The Setup Guide](#the-setup-guide)), comes the **On Call** item, which [on-call mode](#on-call-mode) is switched on with. Below that, and below the lines On Call adds while you are on call, comes the **Snooze** item, which [a snooze](#snooze-for-a-meeting) is started from, with its own lines beside it while there is something to say. Then the menu counts what it has read (_Captured 0 notifications_ to start with) and shows the state of your rules. The bell changes to the slashed one for a rules-file problem, a sound that could not play, a Shortcut that could not run or a Shortcut name the Shortcuts app does not list, as well as for a capture fault. While you are on call it changes to the slashed bell for three more things: capture that has stayed unverified, a muted output while a rule sounds, and an Alert volume of zero. A snooze changes the bell to a moon while it runs, and what a snooze held changes it to a tray until you dismiss it. A problem's slashed bell and an escalation's capsule outrank both.

At the bottom, **Settings…** (⌘,) comes before **Quit SignalLadder** (⌘Q). Its window has a Setup group as well as Launch at login: see [The Setup Guide](#the-setup-guide). If you switched on Launch at login and macOS does not report it as enabled, one line above **Settings…** says _macOS does not report Launch at login as enabled; see Settings_, and the icon does not change. While you are on call the check says it instead, and more: see [the On-Call Check window](#the-on-call-check-window).

### The self-test banner

Silence proves nothing: a quiet Mac and a broken reader look the same. So SignalLadder sends itself a real notification and checks that it can read it back.

- The banner is titled _SignalLadder self-test_. Its body is _SignalLadder canary_ followed by a random code. It has no sound and carries none of your data.
- It runs when SignalLadder starts, about two minutes later, and then every 30 minutes, or every 5 while you are on call. If one fails, it tries again after a minute, then less often, up to every 30 minutes, or every 5 on call. It also runs soon after something that was blocking it clears, such as granting Accessibility, and, while you are on call, when the Mac wakes.
- SignalLadder waits up to five seconds to read it back, then removes it from Notification Centre. It is not counted in _Captured N notifications_, it does not appear in the Inspector, and no rule sees it.
- It is an ordinary banner while it is on screen, so it shows on a shared screen too. While you are on call that is about 12 times an hour.

### Keep SignalLadder's own banners on

The self-test is a real banner, so it has to be drawn. In **System Settings › Notifications › SignalLadder**, leave notifications allowed and shown as banners: on macOS 26, the **Desktop** checkbox; before macOS 26, an alert style other than None. Do not set them to Deliver Quietly or a Scheduled Summary either.

If SignalLadder's own banners are off, it cannot prove it is working, and the health line reads _Cannot verify itself_. Capture of your other apps is unaffected. The switch takes away only the proof.

## The Setup Guide

The rest of this page covers the same ground a step at a time, from the menu, in the order the guide takes it: the permissions and the self-test above, then a first rule, muting the source app, Focus and Launch at login below. The Setup Guide does it in one window, and explains each step before it asks for anything. It is for a new install, and you can open it again whenever you want, from Settings, or from the menu while the menu has a setup line.

**The icon, the popover and the menu.** From 1.3, a click on the menu-bar icon opens a navy popover, and the menu this page describes is on a right-click of the icon, or a click holding Option or Control. The two show the same lines and do the same things, so where this page says to open the menu, either will do. The one thing only the menu has is the list of apps to mute. VoiceOver's press of the icon opens the menu.

> [!NOTE]
> The Setup Guide is built, and what it decides is tested. SignalLadder itself has been run with it in part, on 2026-10-12, on a Mac that was already set up: [What has been seen of the Setup Guide](#what-has-been-seen-of-the-setup-guide), at the end of this section, says what was seen and what was not. A fresh install, the guide opening by itself and most of its steps have not been seen, so read the rest of this as what it is built to do and not as something seen. [The guided first run](architecture.md#the-guided-first-run) in the architecture page lists the same in more detail.

### When it opens

- **On a new install.** When nothing about the guide has been saved and Accessibility is not granted, a window titled SignalLadder Setup Guide opens by itself at launch.
- **When you began it and did not end it.** If you opened the guide and neither finished it nor closed it, it opens again at the next launch. Quitting SignalLadder with the guide open is not closing it, so it opens again then too, even on a Mac that already has Accessibility.
- **Never, once you have finished it or closed it.** Closing the window and pressing **Not now** are the same act, and the guide does not open by itself again. The menu keeps one line for it while a required step is outstanding.
- **Not on a Mac that already has Accessibility and has never met the guide.** Replacing the copy on a Mac that is already set up opens no window. If such a Mac still lacks a first rule, it gets the menu's line and not the window.

When the guide opens, SignalLadder does not ask macOS for Accessibility or for notifications at launch. It asks only when you press the button of that step. When the guide does not open, SignalLadder asks for both at launch, as [First launch](#first-launch) describes.

To open the guide yourself, choose **Open the Setup Guide…** in the Setup group of **Settings…**, or choose the menu's setup line when there is one.

### The window

A rail down the left side lists the eight steps and where each stands, in words and in a symbol: _Done_, _Done, your word_, _To do_, _Not known yet_, _Not yet_, _Blocked_ or _Skipped_. The rail only shows where you are. You cannot click it, go back or jump ahead. Beside it is the step the guide has for you next, large, with its place (_Step 3 of 8_ is Notifications), what it says before it asks, what SignalLadder has read, the lines under that, and its buttons. A step that is already done is passed over, so you may meet fewer than eight. When no step has anything left, the summary takes its place.

**Not now** is at the foot of every step, and not on the summary, and it closes the window. None of the buttons is the window's default button, so a Return meant for something else does not press one. ⌘W closes the window too, as its close box does, and counts as **Not now**. Tab also reaches **Not now**. The window is an ordinary one: nothing waits for you to answer it, and capture goes on behind it. When a press fails or comes to nothing, a sentence beside the button says so. It stays until your next press, a change of step, a different pick or the window's closing.

### The steps

| Step | What it does | It is done when |
| --- | --- | --- |
| **How it works** | Says that SignalLadder is meant to replace an app's notification sound, not add to it, and three limits: the Accessibility permission is broader than SignalLadder's use of it, SignalLadder cannot silence the source app's own sound, and a Focus hides banners. **Continue** records that you have read it. | You pressed **Continue**. That is your word. |
| **Accessibility** | Explains what the permission is for. **Allow Accessibility…** asks macOS for it, and macOS shows its own prompt. **Open Accessibility Settings…** opens the pane. **Check again** reads again. | macOS reports Accessibility as allowed for SignalLadder. |
| **Notifications** | Explains that SignalLadder shows itself a test banner. **Allow Notifications…** asks macOS, where macOS can still show its own prompt. Where notifications are denied, or SignalLadder's own banners would not be drawn, **Open Notification Settings…** opens SignalLadder's page and the step names the settings to look at. Until SignalLadder has found out, the step reads _Not known yet_ and offers **Check again**. | macOS reports that SignalLadder may show notifications and its own banners would be drawn. |
| **Prove it can read** | SignalLadder shows itself a test banner and checks that it can read it. That shows it can read its own banner, and says nothing about your other apps. **Check again** runs one self-test, a real banner on whatever your screen shows. If it fails, the step shows the cause and its advice, with a button for the pane that fixes it: Notifications, Accessibility or Keyboard. A cause no pane fixes, such as capture briefly not attached, has no such button. | Health is verified. Or you pressed **Continue without verifying**, which moves on and leaves the step _Skipped_ and not verified. |
| **First rule** | You make your first rule from a real notification. The step lists the apps SignalLadder has read banners from, by name only. Pick one, and **Make a Rule from This…** opens the rule editor on its newest banner. You choose the ladder there, under _If I don't acknowledge_. Until a banner has arrived, the step shows the practice command from [See what your apps actually send](#see-what-your-apps-actually-send) as text to select. SignalLadder does not run it and does not copy it. The step says the practice banner arrives as Script Editor and that a rule made from it is for practice only. If banners were read and none gave an app name, there is no app to list, and the step says to make the rule from the Inspector. If the rules file cannot be written, the step is _Blocked_, gives the editor's reason and offers **Open Rules File in Text Editor**. While you have rules and none is switched on and makes a sound or speaks, as after saving a rule made here without switching it on, the step says so and offers **Edit Rules…**, so you can switch that rule on and give it a sound. **Make a Rule from This…** pressed again for the same app selects the rule it made before, if you have not changed it, rather than making a second. | An enabled rule with no problems, that makes a sound or speaks, is in effect. |
| **Mute the source app** | Lists the apps your rules reach. **Open Its Notification Settings…** opens the app's page, and **I've Turned Its Sound Off** records your word. Turn off only the sound: banners must stay on. The step reads _Not yet_ until the first rule is done and there is an app to name. | Every app listed is confirmed. That is your word, which nothing can check. |
| **Do Not Disturb and Focus** | Says that a Focus hides banners and that SignalLadder cannot read whether one is on. **Open Focus Settings…** opens the pane, and **I've Checked My Focus Settings** records your word. | You pressed **I've Checked My Focus Settings**. That is your word. |
| **Keep it running** | Says that on-call mode works only while SignalLadder is running. Where registering can succeed, a **Launch at login** box starts ticked. **Continue** with it ticked asks macOS to list SignalLadder as a login item, as Settings' switch does. **Skip**, or **Continue** with the box unticked, asks for nothing. For an item switched off in System Settings, **Open Login Items…** opens the pane. | macOS reports the login item as enabled. Or you pressed **Skip**, or **Continue** without the box ticked, which leaves the step _Skipped_ and not done. |

The guide never asks for a permission, or changes your login items, until you press the button that does. The guide has no button to take back **I've Turned Its Sound Off**. The menu's walkthrough toggles it.

### Check again, and how the guide notices what you did

**Check again** reads again what SignalLadder reads from outside itself: whether Accessibility is granted, what macOS says about notifications, the rules and health. If Accessibility has been granted since SignalLadder started and capture is not running, it starts capture first, as opening the menu does, so that there is something to prove. It also reloads the rules, so a rules file you fixed stops reading as blocked. On **Prove it can read** it runs one self-test as well. **Allow Notifications…** reads again too. **Allow Accessibility…** does not, because you grant it in System Settings. The guide notices when you come back to SignalLadder.

The guide reads again when the app is activated, when you open the menu, when you bring its window to the front, and when a capture or a health change comes in. Nothing polls. So a grant made in System Settings, a rule made in the editor and a first banner arriving show without a button. A change you make in SignalLadder's notification settings is shown by **Check again**, or when you next open the menu. The login item the guide shows can be older than the menu's line until you next come back to SignalLadder.

### The summary

When nothing is left, the summary says where setup stands. Under _What SignalLadder read_ it lists Accessibility, notifications, the test banner (_SignalLadder read its own test banner: verified at 14:02._ when health is verified), the first rule and Launch at login. Under _Your word, which SignalLadder cannot check_ it lists the muting and the Focus. Then it has a line on on-call mode, _When your shift starts: On Call in the menu. It works only while SignalLadder is running, and Launch at login is on._ (or _off_, with _SignalLadder may not start again after a restart or log out._ added), and a line on snooze, _Before a meeting: Snooze in the menu; it quiets only the rules you have ticked._ **Finish** records the guide as finished and closes the window.

### The menu's line, and Settings

While the guide is not finished, and Accessibility, Notifications or a first rule is read to be still to do, the menu has one line directly beneath the health line and its cause, above **On Call**: _Setup is not finished — still to do: Accessibility and a first rule_. It names only the steps that are outstanding, and it never mentions health. Choosing it opens the guide. It is not there while the guide's window is on screen, and it is there while the window is minimised to the Dock, because the line is the way back. It stays after you close the guide, so that a required step cannot be lost without a line, and it goes when those steps are done or the guide is finished. A Mac that was set up before the guide existed gets no line, whatever the health line says.

**Settings…** has a second group, Setup, with a line that says where the guide stands and **Open the Setup Guide…**:

| Settings says | It means |
| --- | --- |
| _The Setup Guide has not been started._ | Nothing about the guide is saved. It adds _Accessibility, Notifications and a first rule are done._ or _At least one of Accessibility, Notifications and a first rule is still to do._ from what SignalLadder reads, and nothing if it has not yet found out about notifications. On a Mac that was set up before the guide existed it reads as not started, with those done. |
| _The Setup Guide was started and has not been finished._ | You opened it and have neither finished nor closed it. |
| _You closed the Setup Guide before finishing it._ | Closing the window and **Not now** are the same act. It adds what is done or still to do, as for not started. |
| _You finished the Setup Guide._ | It is finished, whatever SignalLadder reads now. A permission taken away afterwards is the health line's to say. |

### What it saves

One list of fixed words in SignalLadder's preferences, under `setupProgress`: `started`, `introductionSeen`, `focusAttested`, `dismissed`, `finished`, and `skipped:` with a step's name. Nothing it read is saved. Whether Accessibility is granted, what health says and which rules you have are read again each time, so a permission taken away afterwards is not hidden by something saved. No name, no app and no notification text is in the list. [Privacy](privacy.md) has the detail, and [Starting over](troubleshooting.md#starting-over) says how to clear it.

### What has been seen of the Setup Guide

Seen in the app on 2026-10-12, on macOS 27.2 (build 26B5101f). At 21:14, with the owner's approval, the owner's copy in **/Applications** was replaced in place by a Developer ID build of the Setup Guide's branch at bbbf3fb, which was since rebased onto main as 015a941. No build with the guide had run on that Mac before, so nothing was stored under `setupProgress` at that launch, and the Mac was already set up: Accessibility trusted, notifications allowed, 10 rules active and Launch at login on.

- At that launch no window had opened 10 seconds later and no permission prompt appeared. The status menu, read shortly after, said _Working — verified just now_ and had no setup line.
- Within the next minute the owner opened Settings, which showed its Setup group and **Open the Setup Guide…**, opened the guide from it and clicked through it to **Finish** themselves. Afterwards `setupProgress` held `started`, `introductionSeen`, `focusAttested` and `finished`: the introduction's **Continue**, the Focus step's tick and **Finish**. What each screen they passed said was not recorded.
- Settings then read _You finished the Setup Guide._ beside **Open the Setup Guide…**, with Launch at login on.
- Pressing **Open the Setup Guide…** again opened a window titled SignalLadder Setup Guide with the rail of eight steps (_Step 1 of 8: How it works_ to _Step 8 of 8: Keep it running_) and the summary. Under _What SignalLadder read_ it said that Accessibility is allowed, that SignalLadder may show notifications and its banners would be drawn, _SignalLadder read its own test banner: verified at 21:16._, that a rule that sounds is in effect, and that Launch at login is set. Under _Your word, which SignalLadder cannot check_ it had the mute and Focus lines, then the on-call and snooze lines, and **Finish**. Closing it with its close button closed it and changed nothing stored.

What is tested is what it decides: when it opens, what each step reads and says, what each button asks for, what is saved and how it reads back, the menu's line and Settings' line, and, as text, that the app carries each of those out. The window was also drawn offscreen, in a test program outside the app, for each step and the summary in light, for three in dark, and at a narrower width for one. That drawing of the window was made before the rail said _Done, your word_, before the step shown large lost its line for what it rests on, and before the rows of its two lists were made as they now are, so none of those three was drawn. Settings, with its two groups, was drawn the same way in light at its usual and least widths, and not in dark.

Not seen: a fresh install and the guide opening at launch; the launch prompts being skipped; the menu's line shown; **Check again**; the sentences that stand beside a button where an alert used to; the steps that ask for a permission, make a first rule, mute an app or show the Launch at login box; the rail's state values and VoiceOver; dark mode; macOS 14 and 15; and anything on macOS 26, since the earlier features were seen on 26.7.1 and this was 27.2. Not seen before that sighting, and not recorded in it: the guide opening again at a launch after a quit with it open, and the icon and the Inspector's health line changing the moment you come back to SignalLadder after a grant or a revocation. These live checks are still to do.

On 2026-10-13, on macOS 27.2, the project's live check script ([`Scripts/verify-live.sh`](architecture.md#scriptsverify-livesh)) was run with its default checks, which change nothing but what they open and close and the test banners they post, against a Developer ID build of `main` at d41dfbd (1.0.0) in **/Applications**, with the owner's approval. It passed 15 of 15. Two of those checks bear on the guide: it found no setup line on the menu, and **Settings…** opened a window titled SignalLadder Settings. A default run of the script as it stands at 877ebc3 passed 16 of 16. The script reads the menu and the titles of windows and no window's text, so it saw nothing of the guide's window.

## See what your apps actually send

A rule can only match text SignalLadder has read, and apps do not all put things in the same place. So look before you write anything. Click the icon and choose the **Inspector** tile (⌘I). The menu has **Show Inspector…** (⌘I) as well. The window is titled SignalLadder Inspector.

![The Inspector listing captured notifications, each with the rule that matched it and what SignalLadder did: one played a sound and spoke, the others were silent by rule](assets/screenshots/inspector.png)

When nothing has arrived yet, it says so. _Nothing captured yet. Capture is verified working, so this is simply quiet._ means capture is fine and nothing has come in. If it says SignalLadder cannot confirm it is capturing, read the health line and advice under it first.

To see a row straight away, post a practice notification from Terminal:

```sh
osascript -e 'display notification "Placeholder body" with title "Test title" subtitle "Test subtitle"'
```

It arrives as **Script Editor**. If no banner appears, check that Script Editor is allowed to show notifications in System Settings › Notifications.

The Inspector lists the last 50 notifications, newest first. Nothing in it is saved: it is held in memory and is gone when SignalLadder quits. Each row shows:

| On the row | What it shows |
| --- | --- |
| App name | The app's display name, as SignalLadder read it from the banner, or _(no app name)_. It is a heuristic. |
| Time | When the banner was captured, as HH:mm:ss. |
| Title, subtitle, body | The banner's text lines. Many banners have no subtitle. |
| Banner kind | The banner's accessibility type, such as `AXNotificationCenterBanner` or `AXNotificationCenterAlert`. It follows whether the app is set to Banner or Alert in System Settings › Notifications. |
| _N in the last hour_ | How many notifications that app has sent in the hour up to this one. It reads _N+_ when the 50-row memory overflowed and the true count may be higher. This is how you spot the chatty app. |
| _N suppressed_ | Copies with the same text, every line of it, that arrived within about a second and a half and were folded into this row. Shown only when there are some. |
| Match line | _Matched_ and the rule's name, _Matched no rule_, or _Not evaluated — no rules loaded_. |
| Alert line | What the app did about a match, such as _Played Glass (+6 dB)_, _Silent by rule_ or _Snoozed — no alert_. It is in the darker label colour, and heavier, when you were not alerted as the rule intended. A match a snooze held reads _Snoozed — no alert_ in grey with a moon, since you asked for it. A match that joined an escalation already running reads _Joined an escalation that repeats (match 3), no alert of its own_ when a repeat was about to sound for it, in grey with a symbol of arrows merging, or the words of the alert it played followed by _— joined an escalation (match 3)_. A second read of the same banner, within about a second and a half of the first and with more or less of its text, that matched the rule the first read set off reads _Already set off by an earlier read of this banner, no alert of its own_ in grey with two squares, and plays nothing. See [what the app records](rules-format.md#what-the-app-records), [Snooze for a meeting](#snooze-for-a-meeting) and [A burst of matches](#a-burst-of-matches). |
| Escalation line | Shown only when the rule that matched has an escalation: _Escalating_, _Acknowledged at 14:05:12_ or _Missed while asleep, found on waking at 14:20:31_, then, once a burst has joined it, how many matches it stands for, then how far it got, such as _Escalating — 7 matches — reached tier 3 — repeated 2 of 20_. It never shows what a repeat said. It is on the row of the match that began the escalation, and the rows of the matches that joined it say which match they were. See [Alerts that keep going until you answer](#alerts-that-keep-going-until-you-answer). |
| Blue line | What your current rules _would_ do with this notification, shown only when that differs from what happened. It never plays anything. See [testing a rule](rules-format.md#testing-a-rule-before-you-trust-it). |
| **Raw** | The banner's unparsed text. Open it when you are not sure which field something landed in. |
| **Make a Rule from This…** | Starts a rule from this notification. See the next section. |

Some things to keep in mind as you read it:

- **SignalLadder sees only what macOS draws.** A notification appears in the Inspector only if macOS shows it as a banner or alert on screen. One that macOS sends straight to Notification Centre never does: with Do Not Disturb or a Focus on, banners switched off for the app, Deliver Quietly, or a Scheduled Summary. Both the Banner and Alert styles are seen.
- **Look; do not assume.** The project has not yet recorded what a real Microsoft Teams @mention looks like in these fields, so there is no ready-made "mentions me" rule. Build yours from what your own Inspector shows.
- **The fields you can match** are App, Title, Subtitle, Body, Any text (the raw text) and Banner kind. [Rules format](rules-format.md#fields) says what each holds.

## Make your first rule

![The rule editor with a rule selected: the numbered list with a ladder strip on each row, the conditions, Matching notifications with two matches, If I don't acknowledge set to On call, the four tier capsules with Tier 1 selected, and its sound and speech settings](assets/screenshots/rule-editor.png)

1. **Start from a real notification.** In the Inspector, find one you would want to hear about and choose **Make a Rule from This…** on its row. The editor, titled SignalLadder Rules, opens with a new rule named “New rule for Microsoft Teams” (or whichever app it came from). Its condition is App is Microsoft Teams, it is **switched off**, and it has **no alert**. It is placed just above the first rule that would already take that notification, or last if none would. You can also open the editor from the **Rules** tile (⌘E), or from the menu with **Edit Rules…** (⌘E), and add a rule with the **+** button. The Setup Guide's first-rule step opens the editor on a notification in the same way, from the app you pick in its list.

2. **Name it.** Change the **Rule name** to something you will recognise in the Inspector and menu.

3. **Narrow the condition.** _App is Microsoft Teams_ matches everything Teams sends, which is the noise you are trying to cut through. Under **When a notification matches**, choose **Add Condition from This Notification**. It offers one condition per field, taken from the notification you started from. Pick one, then shorten its value to the part that matters. A new condition joins the first one, so the rule matches only when all of them do. **Add Condition on…** adds one that is not about the notification's text: the **Time of Day** on chosen days, the **Screen Lock**, or **How Often the App Is Sending**, such as at least 5 in the last 10 minutes. On the one Mac measured, nothing was captured while the screen was locked, so a rule that asks for a locked screen may never match, and the editor says so beside it: do not hang an alert you depend on from it. [Time, screen lock and send rate](rules-format.md#time-screen-lock-and-send-rate) says exactly what each matches.

   Each condition has a field (App, Title, Subtitle, Body, Any text or Banner kind), an operator (**is**, **is not**, **contains** or **matches pattern**) and a value. Matching ignores case and accents. In a pattern, `*` stands for any run of characters and `?` for exactly one, and the pattern must cover the whole field. **All of these** and **Any of these** switch a group between requiring every condition and requiring any one. The circled-ellipsis menus beside a group or a condition add, group, negate and remove.

   For example, keep _App is Microsoft Teams_ and add _Any text contains "incident"_.

4. **Watch the dry-run.** Under **Matching notifications**, beneath the conditions, the editor tries the rule on every notification SignalLadder is holding as you edit. While the rule is off it reads _In this draft: would match 2 of the last 6 notifications when switched on._ Once it is on, _In this draft: matches 2 of the last 6 notifications._ The matches are listed beneath. If nothing matches, or too much does, adjust the condition until the list is what you meant.

5. **Move it above a rule that takes its notifications.** Rules are tried from the top and the first enabled rule that matches wins, so a notification only ever sets off one rule. If another rule takes some of yours, the dry-run says so: _1 more is taken first by “Rule”, above it._ Choose **Move Above “Rule”**, or drag the rule by its handle in the list. The label under the list reads _Top rule wins_.

6. **Choose an alert.** Under **Then**, **Tier 1**, the first alert, is selected. Its settings are beneath **If I don't acknowledge** and the four capsules. Pick one:

   | Choice | What the editor says it does |
   | --- | --- |
   | **No Alert** | Matching notifications are marked in the Inspector. Nothing plays. |
   | **Silent** | Matching notifications are claimed and stay quiet: no rule below can sound for them. |
   | **Sound** | Plays this sound when a notification matches. |
   | **Speech** | Speaks a line built from the notification when one matches. |

   - **For a sound**, choose it from the list (the macOS sounds, plus any of your own) and press **Test Sound** to hear it exactly as the alert will play it. Set the **Gain** from −40 to +12 dB. Every sound is level-matched, so at 0 dB each one peaks at the same level, however loud its file is. A very quiet file is boosted by at most 24 dB, so it can stay quieter than the rest. To use a sound of your own, press **Add Sound…** and choose the file, or drop it on the sound: it is copied into your sounds folder, checked and chosen for the alert. **Show Sounds Folder** opens that folder. To shorten a sound, fade it, repeat part of it or make a part of it quieter, press **Edit Sound…** beside **Add Sound…** (it is off if the sound cannot be found). The sound editor shows the sound as a waveform, plays it as the alert will, and says in a sentence when it would make a poor alert. **Save as New** keeps the result as a sound of your own and the alert then names it, as a change to the rule you save; **Save** replaces a sound of yours, asking first how many rules use it. A macOS sound is only ever copied. To make a sound from nothing, press **Make a Sound…**, between the two. A sheet builds one out of pulses: start from one of six patterns, set the pitch, the pulse length, the gap between pulses and how many there are, and press **Play** to hear it as the alert will play it. **Make** keeps it as a sound of your own under the name in the field and chooses it for the alert, as a change to the rule you save. Under **Parts** you can also put a sound of yours or a macOS sound, or a silence, before or after the pattern, and the whole is made as one sound. A part can be a word too: type it beside **Word**, choose a voice and press **Add Word**, and it is said once and kept in the sound as audio. [Rules format](rules-format.md#sounds) has the rest. Turn on **Also speak it** to play the sound and then speak.
   - **For speech**, pick a **Voice**, adjust what it **Says** (`{app}: {title}` unless you change it) and press **Test Speech**. It reads a made-up notification, so nothing real is spoken aloud.
   - **If you hear nothing**, the editor warns you when the Mac's output is muted or at zero volume.

   [Rules format](rules-format.md#alerts) has the rest.

7. **Decide what happens if you do not acknowledge.** A rule that only needs to sound once can skip this. Under **Then**, above the first alert, **If I don't acknowledge** is a choice of four, and the sentence under it says in words what you chose:

   | Choice | What it does |
   | --- | --- |
   | **Off** | Nothing happens after the first alert. |
   | **Gentle** | After 10 seconds a panel stays on screen until you acknowledge it. |
   | **On call** | The panel after 10 seconds, then the first alert's sound again every 30 seconds, up to 20 times or 10 minutes. |
   | **Wake me** | The panel after 5 seconds, then the same every 15 seconds, with no limit on repeats or time. It keeps sounding until you acknowledge it, and asks macOS to keep the Mac awake meanwhile. That request has not yet been tested on a Mac that can sleep: see [Things to know](#things-to-know). |

   The three that do something are offered once the rule has a first alert, and a **Silent** one counts. Beneath the presets the ladder is four capsules, **Tier 1** to **Tier 4**; click one for its controls: the first alert in tier 1, and a switch for each of tiers 2 to 4, their delays, the repeat's alert, interval and limits, and the last step. To page your phone, click **Tier 4**, switch on **Tier 4**, choose **Shortcut**, type its name exactly as it is in the Shortcuts app and press **Test Shortcut**. That really runs the Shortcut, with a test notification, so if it pages you, you will be paged. [Alerts that keep going until you answer](#alerts-that-keep-going-until-you-answer) says what each tier does, and [In the rule editor](rules-format.md#in-the-rule-editor) has the rest. These controls were drawn and driven in a test program outside the app, and have since been opened in SignalLadder itself. Their live checks are still to do.

8. **Decide whether a snooze may hold it.** Beneath the ladder is a switch, **Stay quiet while I have snoozed**, which is off. Leave it off for any rule you would want to hear during a meeting. Tick it for a rule you are content for a [snooze](#snooze-for-a-meeting) to hold, and read the caption beneath it, which says what the snooze does for that rule. A snooze holds the whole rule, its panel and repeats included, and only if the rule makes a sound or speaks and its last step is not a Shortcut. No preset ticks it. The switch and its caption were seen in the app on 2026-10-05, unticked, with the caption for a box not yet ticked on a rule a snooze may hold. Ticking it in the editor has not been seen, though a rule with it set, which the live check wrote into the rules file itself, was seen held: see [What has been seen, and what has not](#what-has-been-seen-and-what-has-not).

9. **Switch the rule On.** Use the **On** switch beside the rule name, or the checkbox in the list.

10. **Save.** Press **Save** (⌘S). The bar at the top changes from _Unsaved changes — not in effect until you save_ to _Saved and in effect_. Saving takes effect at once. You do not need **Reload Rules**. The menu's rules line now counts it, for example _Rules: 1 active_.

A filled triangle beside a rule, or _Saved and in effect — except that 1 rule has problems and does not run_, means a rule has something to fix. The problem is written under its name.

When a matching notification arrives, its Inspector row reads _Matched_ and the rule's name, then what was done, such as _Played Glass_. The menu shows the last one as _Last match: … at 14:02 — Played Glass_, or, for a match a snooze held, _Last match: … at 14:02 — held while snoozed_.

### Prove it before you trust it

A rule with no alert is a safe way to check its matches against real traffic. Save it switched on with **No Alert**, let a few notifications arrive, and read the Inspector. Matching rows say _Matched_ and the rule's name, then _Silent — this rule has no alert_. Nothing plays. When the matches are right, choose **Sound** and save again.

If you practise on the Script Editor notification from earlier, delete the practice rule afterwards: select it and press Delete, or use the **−** button. The editor asks first when deleting would lose work that **Revert** cannot bring back: a rule you have not saved, or one changed since you last saved. It also asks when the rule's last step runs a Shortcut. A saved rule you have not changed is deleted at once, and **Revert** brings it back until you save. **Revert** itself always asks, since it discards every change since you last saved. In both questions **Cancel** is the default button, so Return keeps your work.

### Alerts that keep going until you answer

A match sounds its alert once. If you cannot afford to miss it, give the rule an **escalation**, and SignalLadder keeps going until you acknowledge it. The rule's own alert is tier 1. Up to three more tiers follow, each optional, and each timed from the match, not from the tier before:

2. **A panel** appears over every app after a delay.
3. **An alert repeats** on a timer, up to a cap. It can be a different sound from the first.
4. **A last alert plays, or a Shortcut runs**, after a delay of its own. A Shortcut can reach your phone.

The first alert, the repeat and a last alert each choose a sound of their own, and each has its own **Make a Sound…**. Every sound is level-matched, so a louder file does not make a later tier more insistent. Each alert has its own **Gain**, and beyond that what can differ is the pattern. Opened from the repeat, the sheet starts from a more urgent pattern than the first alert's, with a shorter gap, a higher pitch and two more pulses, and from the last alert from one more urgent again. The name it suggests says which step the sound is for, such as _Pulse repeat_ or _Pulse final_, and the sound it makes is chosen for that step and no other.

Only one alert plays at a time, so a new one cuts off one still playing, except that a rule with no escalation never cuts off one that has: while a page is sounding, its match plays nothing, and its row says _Not played: a page was sounding_.

The rule editor sets one up: see step 7 of [Make your first rule](#make-your-first-rule). You can also write it in the rules file (see [Writing rules by hand](#writing-rules-by-hand)) and choose **Reload Rules**. The editor shows what you wrote and keeps it when you save. In the file, put the rule in the `"rules"` list of a file that starts with `"version": 4`. This rule uses all three later tiers:

```json
{
  "name": "On-call mentions",
  "condition": { "field": "title", "op": "contains", "value": "mentioned you" },
  "alert": { "sound": "Glass" },
  "escalation": {
    "tier2": { "delaySeconds": 10 },
    "tier3": { "action": { "sound": "Hero" }, "intervalSeconds": 30 },
    "tier4": { "afterSeconds": 120, "shortcut": "Page me" }
  }
}
```

For a notification titled _Alex Example mentioned you_, Glass plays at once. After 10 seconds the panel appears. Hero repeats every 30 seconds. Two minutes after the match, the Shortcut named _Page me_ runs. The rule sets no caps, so the default caps apply: the repeats stop after 20 of them or after ten minutes, whichever comes first. [Rules format](rules-format.md#escalation) has every key, its default and how to change a cap.

The Shortcut's name must match one in the Shortcuts app exactly, capitals included, and SignalLadder checks it when the rules load, and again at each self-test, every 5 minutes on call and every 30 off, on waking and when on-call mode is switched on. If no Shortcut has that name, the rule is not refused. It stays in effect, first alert included, and tier 4 still tries the name when it fires. But the menu shows a ⚠︎ line, the bell turns to the slashed one and the editor says so beside the name, so you find a typo now and not when the page matters. Make the Shortcut first, and press **Test Shortcut** in the editor to run it with a test notification. It runs with four fields of the notification (app name, title, subtitle and body) as JSON in a temporary file. The file is deleted as soon as the Shortcut ends. In a long escalation that a burst has joined the Shortcut can run again, and each run writes the file again, with the four fields of the match that caused it. This is the one place SignalLadder itself writes a notification's text to disk; the only other is text you put into a rule yourself. **Test Shortcut** writes the same file, holding a made-up test notification and none of yours. What the Shortcut does with it is up to you. See [Privacy](privacy.md). Try the Shortcut yourself in the Shortcuts app before you rely on it.

#### A burst of matches

A busy channel can match the same rule many times in a minute. SignalLadder treats that as one escalation and not as one for every match, so a burst is one panel row, one ladder, one count and one phone page.

> [!NOTE]
> Joining a burst is built, and what it decides is tested with an injected clock. SignalLadder itself has been run with it in part: on 2026-10-13 the live check's own test banners joined one escalation in the app, and the menu's count of them was checked against the system log. No real burst, no panel row, Inspector row or quit prompt with a count, and no menu held open while a banner joined has been seen, so read the rest of this as what it is built to do and not as something seen. The last item of this section says what was seen, and [One escalation for a burst](architecture.md#one-escalation-for-a-burst) in the architecture page lists the same in more detail.

- **What joins.** While a rule's escalation is still repeating, every further match for that rule joins it, however long the burst goes on. There is no time limit, because a time limit would start a second ladder as soon as a match fell outside it. For a ladder with no repeat, such as **Gentle** or a panel with a Shortcut, a match joins when it comes within 60 seconds of the escalation's last match, and the 60 seconds start again with each match. A match after a longer quiet begins a new escalation, with its own row and its own page.
- **What does not.** A match for another rule, and a match for a rule whose ladder you have changed since the escalation began: the old one runs on, to its caps or until you acknowledge it, and the new match begins its own. A match after you acknowledged the escalation, after it stopped repeating or after it was missed while asleep. A rule with no ladder, whose every match plays its own alert. A match a snooze holds. And a rule with no `id` in the rules file, because it gets a new one each time the rules load: after **Reload Rules** the next match begins its own escalation. Saving from the rule editor writes an `id` for every rule.
- **What you see.** The panel has one row, a block in its tier's colour with the tier's number large beside the words, and the count after its start time: _On-call mentions_, and beneath it _since 10:42 — 7 matches — repeat 03/20_. The menu says _3 alerts escalating (14 matches)_, with the matches in brackets only when they outnumber the alerts. The Inspector's row for the match that began it reads _Escalating — 7 matches — reached tier 3 — repeated 3 of 20_, and the row of each match that joined says which one it was. The ladder's start and its tiers are counted from the first match. A count is of matches and never of messages, because capture can read one banner twice. It is kept by the escalation, so it does not fall when the first row ages out of the Inspector's 50, and it holds no word of what a notification said.
- **What a joined match plays.** Its own first alert, sound and spoken line, through the same path as a repeat, so it counts as the escalation's sound and acknowledging the last escalation stops it. It plays nothing, and its line is not spoken, only when all of these hold: a repeat is due within the next 60 seconds, or within one interval if that is shorter; that repeat is not the last the ladder will make; the repeat makes a sound; and something from the escalation has already been heard without a fault, which is the last repeat if there has been one and otherwise the first alert. Its row then reads _Joined an escalation that repeats (match 3), no alert of its own_. A repeat that failed, sounded into a muted output or could not speak its line is not proof that anything will be heard, so the next match plays its own. With **Wake me** or **On call** a repeat is never more than 30 seconds away, so once something has been heard a joined match is silent, except one that joins in the interval before the last repeat **On call** will make, which plays its own alert. **Wake me** has no last repeat. With a Custom repeat of 5 minutes or longer a joined match is silent only in the minute before a repeat. A ladder with no repeat plays every match's alert, and each match of a burst on **Gentle** sounds.
- **What that costs.** The repeat plays the first match's alert, so a silently joined match's own spoken line is never voiced, and two different incidents in one burst can sound like one. The panel and the menu name the rule and count matches and nothing more. It is a trade made on purpose, with silence only where something is about to be heard.
- **When the phone is paged again.** A Shortcut at tier 4 runs once when its time comes, with the fields of the match that began the escalation. After that, a match that joins runs it again, with its own four fields, when no run is still going and the last began 10 minutes or more ago. A match that joins sooner is owed a page. SignalLadder keeps that one notification in memory, replacing an older one that was owed, and when 10 minutes have passed since the last run began it runs the Shortcut once with its fields and forgets it. So a second incident in a long escalation is paged, a burst is paged no more often than every 10 minutes, and the last incident of a burst is not left unpaged however long nothing matches after it. A match at 10:07 of an escalation whose Shortcut ran at 10:02, with nothing after it, is paged at 10:12.
- **A page that failed is tried again.** When the last run failed, the next match that joins runs the Shortcut again at once, inside the 10 minutes, since a page that did not go should not wait. Never while a run is still going: one run is out at a time, and a page owed behind one looks again every 5 seconds. A run that fails while a page is owed runs that page at once. Each failure is held, as _Shortcut did not run_, in its turn.
- **When nothing is owed.** Before tier 4 has run, since tier 4 pages with the first match's fields, and for a ladder whose last step is an alert. Acknowledging cancels a page owed, and so does a sleep long enough to end the escalation. The cap on repeats does not, because a capped escalation still runs its tier 4. While a page is owed the Mac is asked not to idle-sleep, as it is while any tier is to come.
- **The Shortcut's input is unchanged.** The same four fields, with no count, so a page cannot say how many matches there were.
- **Acknowledging closes the burst.** The next match begins a new escalation and sounds its alert.
- **The menu and the quit prompt.** Capture runs while the menu is open and while the quit prompt is up, so a match can join an alert in those seconds. The popover's and the menu's **Acknowledge** act on the alerts they listed as they listed them, and leave one whose count has grown since: the match that joined it is one you were not shown, may have been silent and may be owed a page. It stays escalating, the next popover or menu lists it with its new count, and a click on that one ends it. The panel's buttons and the hotkey act on what is listed now. The quit prompt asks again, naming the matches, when the total number of matches has grown since it named them, as in _1 alert (3 matches) is still waiting to be acknowledged. Quit anyway?_ It compares totals, so acknowledging another alert from the panel or with the hotkey while it is up can offset a match that joined, and then **Quit** goes ahead without asking again.
- **What has been seen, and what has not.** On 2026-10-13, on macOS 27.2, against a Developer ID build of `main` at d41dfbd (1.0.0) in **/Applications**, with the owner's approval, the live check script ([`Scripts/verify-live.sh`](architecture.md#scriptsverify-livesh)) was run with `--escalation` and passed 27 of 27. It wrote a rule of its own, first in `rules.json`, that matches only a banner with a title no real page has, and posted five banners of its own. The menu said _1 alert escalating_, with **Acknowledge**, after the first. After the other four it said the escalation stood for 5 matches, which is the number of banners the system log said were presented from the script's own poster. That is the first time one escalation for a burst was seen in the app. The script then chose **Acknowledge** in the menu, and the menu no longer said anything was escalating, and it put `rules.json` back byte for byte. These were the script's own rule and banners, not the rules of the person whose Mac it was, and not a real page. What is tested is what it decides: which match joins, what it plays, when the Shortcut runs and when a page is owed and sent, the words on the panel, in the menu and in the Inspector, and the two guards, with an injected clock and closures that stand in for the sound, the Shortcut and the screen. Not seen: a real burst on anyone's own rules, whether one that repeats or one that does not; the panel or the Inspector with a count, whether the longer panel row wraps to three lines at its width, whether the longer Inspector row fits, and the merge symbol at row size; a menu held open while a banner joined, a banner joining while the quit prompt was up and the longer prompt; a joined match's alert and a repeat standing in for it heard; a Shortcut run a second time and a real page owed and sent; a real sleep; and any of it on macOS 14, 15 or 26. These live checks are still to do.

#### Acknowledging

Acknowledging stops every step still to come, and closes a burst. There are three ways to do it:

- **In the panel**, for a rule that has a panel step. It sits over every app and every Space, full-screen apps included, and does not take focus; over full-screen apps and other Spaces, that was seen in a test program on macOS 26.7 and has not yet been checked in the app itself. It has one row for each escalation, up to six, with a last line counting the rest, newest first. A row is a block in its tier's colour with the tier's number large beside the rule's name, such as _On-call mentions_ beside a 3 with _since 14:02 — repeat 02/20_ beneath, with the count of matches after the start time, as _since 14:02 — 7 matches — repeat 02/20_, once a burst has joined it. On a screen too short for six rows it shows as many as fit, and each row has an **Acknowledge** button. It names the rule and never what the notification said.
- **In the popover or the menu.** A click on the icon opens the popover. While anything is listed, it shows a block for each, up to three and then _and N more_, and one **Acknowledge** button, or **Acknowledge All (3)** when there are several. In the menu, opened by a right-click or a click holding Option or Control, **Acknowledge** is the top item, or **Acknowledge All (3)**. Beneath it, the menu counts them, as _1 alert escalating_, or _3 alerts escalating (14 matches)_ when matches have joined them. Neither changes while it is open, so nothing can move under your pointer, and the button or item acts on the alerts it listed when you opened it. An alert that began while it was open stays escalating, with its sound, and so does one that a match joined in that time. The next time you open the popover or the menu it is listed, with its new count. That was tested and tried on a menu in a test program. In the app itself, capture was seen running behind a held menu on 2026-10-02, but the menu holding still has not been seen.
- **With the keyboard.** ⌃⌥⌘A (Control-Option-Command-A) acknowledges everything listed, from any app, including an alert that began or was joined while the menu was open. It does nothing when nothing is listed. It needed no permission prompt on macOS 26.7, and other versions have not been checked. If it does not work on yours, the popover, the menu and the panel still do.

Acknowledging the last one also stops an escalation's sound that is still playing. It never cuts off the alert of an ordinary rule.

While an escalation is live, and nothing is wrong, the menu-bar icon is a capsule in the tier's colour holding the tier's number and the repeats, such as _3 04/20_, and it alternates with the same capsule in navy. A row in the Inspector for a rule that escalates gains a line that says how far it got, how many matches it stands for once a burst has joined it, and whether you acknowledged it.

#### Things to know

- **Failures are reported.** A repeat, a last alert or a Shortcut that fails is reported the way a failed first alert is: a ⚠︎ line in the menu and the slashed bell. A Shortcut that is not installed reads _⚠︎ On-call mentions at 14:04: the Shortcut "Page me" is not installed_. It stays until that same Shortcut starts again, from a later escalation, from the next match of a burst that runs it again, or from **Test Shortcut**, or until you quit. Another Shortcut starting does not clear it. Nor does changing the rule to name a different Shortcut: testing the new name leaves the old name's failure where it is. SignalLadder never waits for a Shortcut. It counts one as started if it is still running after a second or exits successfully.
- **Keeping the Mac awake.** While a tier is still to come, or a page is owed to a match that joined a burst, SignalLadder asks macOS not to let the Mac sleep on its own. It does not keep the display awake. That request has not yet been tested on a Mac that can sleep. While you are on call SignalLadder makes the same kind of request for as long as the mode is on, a separate one that an escalation ending does not release: see [On-call mode](#on-call-mode).
- **A long sleep.** If the Mac does sleep for more than five minutes during an escalation, the escalation ends as _missed while asleep_ when the Mac wakes, rather than sounding alerts that are hours old. A Shortcut it had not run, such as the one that pages your phone, runs once on waking, so the page is late rather than lost. It stays in the menu, and on the panel if the panel had appeared, until you acknowledge it. After a shorter sleep the ladder resumes. Sleep is measured as the time on the clock less the time the Mac was awake. Apple documents that awake time stops during sleep, but that has not yet been checked on a Mac that sleeps.
- **Quitting.** While anything is listed, or while you are on call, quitting asks first. It stops every alert still escalating, or, with only missed alerts listed, forgets them: nothing more will sound or show, and a Shortcut not yet run will not run. While you are on call it also ends on-call alerting and the faster self-test, and nothing is captured until SignalLadder is running again. If another alert begins while the question is up, or the total number of matches grows because one joins an alert it named, choosing **Quit** asks again and names the new count, and the matches when more have joined. The totals are compared, so acknowledging another alert while the question is up can offset a match that joined, and then **Quit** goes ahead without asking again. That question is not asked at a log out, a restart or a shut down, nor at a quit that comes within 2 minutes of the system saying one is under way. An unsaved rule draft still asks whether to save it first, and that holds a log out until you answer it; so do edits in the sound editor that are not saved, asked about after the draft. A real restart with no prompt showing and a real log out with the prompt already showing were seen, on 2026-10-02 and 2026-10-05. A shut down, and a log out with no prompt showing, were not: see [What has been seen of on-call mode](#what-has-been-seen-of-on-call-mode).
- **A snooze does not stop one.** A snooze holds matches that have not begun and never touches an escalation already running: its tiers still fire, its Shortcut included, and it stays listed until you acknowledge it. A match a snooze holds does not join one either: it is counted with what the snooze held, and not among the escalation's matches. See [Snooze for a meeting](#snooze-for-a-meeting).
- **Focus still applies.** An escalation starts only from a notification SignalLadder read. If a Focus hid the banner, nothing escalates. See [Check Do Not Disturb and Focus](#check-do-not-disturb-and-focus).

### Writing rules by hand

Rules live in a JSON file you can edit yourself: choose **Open Rules File in Text Editor…** in the menu, then **Reload Rules** (⌘R) after saving. If a mistake leaves the file unreadable, the rules that were running keep running, and the menu says the file could not be read. [Rules format](rules-format.md) is the complete reference: every key, operator, alert and error message.

## Mute the source app

SignalLadder reads notifications. It does not stop the app that sent one from playing its own sound. Until you switch that sound off, every alert plays on top of the app's own ping, and that ping, one for every message, is the noise that taught you to stop listening. Turn the app's own sound off and SignalLadder becomes its only voice: silent by default, and sounding only for the notifications your rules pick out.

Once a rule with a **Sound** or **Speech** alert is on and saved, and it names an app with _App is_, the menu gains a walkthrough. It is in the menu only, opened by a right-click on the icon or a click holding Option or Control, and the popover has none:

1. **Open the walkthrough.** The menu item reads _⚠︎ Not confirmed muted: Microsoft Teams_, with up to three names and then _and N more_. It covers every app such a rule names, and any app that has set one off since SignalLadder started, which is how apps a rule reaches by a pattern get listed. Its submenu explains the steps and lists each app as _Microsoft Teams — not confirmed muted_.

2. **Open the app's notification settings.** Choose the app, then **Open Notification Settings for Microsoft Teams…**. System Settings opens at that app's own Notifications page. If SignalLadder cannot find the app it says _SignalLadder couldn't find “Microsoft Teams” among your apps._ If two apps share a name it says _More than one app is called “Microsoft Teams”._ In either case it opens the Notifications list and shows you the name to look for.

3. **Turn off the app's sound.** Switch off the sound for its notifications. Leave the banners on. SignalLadder reads banners, so an app whose banners are off cannot be captured. Some apps also have a sound setting of their own inside the app; check there too if you still hear one.

4. **Tick it in the menu.** Back in the walkthrough, choose the app again and then **I've Turned Its Sound Off**. The app now reads _Microsoft Teams — confirmed muted_, and the top item reads _Confirmed muted: Microsoft Teams_. SignalLadder remembers the tick between launches.

> [!NOTE]
> SignalLadder cannot check that the app is muted. macOS keeps notification settings where other apps cannot read them, so the tick records your word, and the menu says _confirmed muted_, not _muted_. If you ever hear two sounds for one notification, the Inspector row shows which was SignalLadder's: it says what it played. The other was the source app's.

The Setup Guide's mute step lists the same apps and records **I've Turned Its Sound Off** in the same checklist, so the guide and the menu agree. The guide cannot take a tick back. The menu's walkthrough toggles it.

## Check Do Not Disturb and Focus

SignalLadder reads banners, and Focus modes decide whether macOS draws them.

> [!IMPORTANT]
> While Do Not Disturb or another Focus is on, macOS does not draw banners, so SignalLadder captures nothing and no rule can fire. For an on-call Mac this matters most: the hours you most want an alert can be the hours a Focus is on.

Check this once, and again whenever you change a Focus:

1. **Look at your Focus modes.** Open **System Settings › Focus**, or choose **Open Focus Settings…** at the bottom of the mute walkthrough. Look at Do Not Disturb and any other Focus you use, and at any that turn on by themselves.

2. **See whether one turns on when your screen locks.** This has been seen in practice: on the Mac SignalLadder was developed on, Do Not Disturb was on while the screen was locked. Lock the screen, wait a moment, unlock it, and check whether a Focus is showing as on.

3. **Allow the source app through.** In each Focus you use, allow the app you are muting to notify you. An app allowed through a Focus still draws its banners, so SignalLadder can still see them.

4. **Test it once with the real app.** Turn the Focus on, have the source app send you a notification, and check that it reaches the Inspector.

SignalLadder cannot read whether a Focus is on. What it can do is notice that its own self-test banner never appeared. Then the health line reads _Cannot verify itself_, and the advice beneath it usually lists Do Not Disturb and Focus modes among the causes. Self-tests run every 30 minutes, or every 5 while you are on call, so that warning can take that long to show. While you are on call, the [check window](#the-on-call-check-window) always carries a note that a Focus hides banners and that SignalLadder cannot read whether one is on.

The Setup Guide's Focus step carries this advice. **Open Focus Settings…** opens the pane, and **I've Checked My Focus Settings** records that you have looked. That is your word and not a reading of any Focus, which SignalLadder cannot take.

## On-call mode

Everything above sets SignalLadder up. On-call mode is for the hours when you are the one who must be reached. It makes SignalLadder check itself more often, keep beeping while something is wrong, ask the Mac not to sleep, and list what it cannot see. It changes nothing a rule does or matches. It is also not the **On call** choice in the rule editor, which is a ladder that applies whenever its rule matches, whether or not you are on call.

> [!NOTE]
> On-call mode is built, and what it decides is tested. SignalLadder itself has been run with it in part: [What has been seen of on-call mode](#what-has-been-seen-of-on-call-mode), at the end of this section, says what was seen and what was not. Its other live checks are still to do, so read the rest of this as what it is built to do and not as something seen, apart from what that section lists. [On-call mode](architecture.md#on-call-mode) in the architecture page lists the same in more detail. The finding about Launch at login and its button have not been seen on a real screen: see [Keep it running](#keep-it-running).

### Switch it on

Open the menu and choose **On Call**. It gets a tick. From then on:

- **It is saved.** SignalLadder keeps the time you switched it on, so the mode is still on after a relaunch. It never switches itself off, and the menu says since when, as _On call since Mon 09:00_, so a switch you forgot is there to be seen.
- **A self-test runs at once**, and, if it passes, another about two minutes later. Each is a real banner, drawn on whatever your screen shows, a shared screen included.
- **Self-tests run every 5 minutes**, in place of every 30. That is about 12 banners an hour. The health line reads _Unverified_ once the last success is more than 6 minutes old, in place of 31. There is no setting for the interval, because a setting could hide an outage behind a long one.
- **A fault keeps beeping.** Off call, a change to _Cannot verify itself_, _Could not read some banners_ or _NOT capturing notifications_ beeps once. On call it beeps at once, then six more times 5 minutes apart, so seven times in the first half hour, and then every 30 minutes for as long as the fault stands. The banner still comes once, and only when SignalLadder's own banners can be shown.
- **Capture that stays unverified is a fault.** The health line can read _Checking…_ or _Unverified_ while nothing has failed, and off call that never sounds. On call, capture that has stayed unverified for 10 minutes beeps on the same schedule, with no banner. If the Mac has woken since the last self-test that was verified, the limit is 2 minutes from the wake.
- **A wake runs a self-test**, and, if it passes, another two minutes later. A self-test just after a sleep can fail once on a healthy app, so you may hear one _did not complete_ beep, and the retry a minute later clears it. That has not yet been seen on a Mac that sleeps.
- **The Mac is asked not to idle-sleep.** SignalLadder holds a request of its own for as long as the mode is on, and an escalation ending does not release it. It costs battery. It is not a lid close: a closed lid, or a sleep you choose, still sleeps the Mac, and the display is not held. On 2026-10-02 it was seen taken when the mode was switched on and released when it was switched off, and it was taken at launch when SignalLadder came back on call after a restart that day and after a log out on 2026-10-05. Whether the request keeps a Mac that can sleep awake has not yet been tested.
- **The icon has a state for it.** A bell with a filled badge, described as _SignalLadder — on call_, with _self-test every 5 minutes_ added only while self-tests are running. A problem's slashed bell outranks an escalation's capsule, which outranks a snooze's moon and the tray that stands for what a snooze held, and those outrank this one. While the moon or the tray shows and you are on call, its description and tooltip say so. The normal bell already has a badge, so the difference is small, and whether it is easy to see at menu-bar size has not been judged on a real menu bar.
- **It ends a snooze.** One that is running stops, keeps what it held and makes no sound, and the menu says _Snooze ended — you are on call_. You can start one while you are on call: see [Snooze for a meeting](#snooze-for-a-meeting).
- **Quitting asks first.** See [Quitting](#things-to-know).

The beeps follow the Mac's **Alert volume** (System Settings › Sound), which is a setting of its own and apart from the output volume and the mute switch. That is what macOS is reported to do, and it has not yet been tested. SignalLadder reads the setting. When it reads zero, the menu and the check window say that its beeps cannot be heard, whatever the output is doing.

### What the menu shows

While you are on call, beneath the health line and its cause:

- **On Call**, ticked. Choose it again to switch off.
- _On call since Mon 09:00 — self-test every 5 min_. The cadence is named only while self-tests are running. When one cannot run, it reads _— self-tests are paused, see the health line_, and before the first health check has said, it names neither.
- _Keeping this Mac awake: costs battery; a closed lid still sleeps it_, while the request is held.
- One short line for each thing the menu's other lines do not already say, with a ⚠︎ before the urgent ones. They are _⚠︎ Alert volume is zero, so beeps are silent — see On-Call Check_, _⚠︎ No rule is enabled, so nothing will alert you_, _⚠︎ May not start after a restart or log out — see On-Call Check_, _A match only shows the panel: no rule sounds or runs a Shortcut_, _⌃⌥⌘A does nothing: acknowledge from the panel or the menu_ when that hotkey could not be set up, and the two notes, _A Focus hides banners and cannot be read — see On-Call Check_ and _A Mac that sleeps captures nothing; SignalLadder cannot wake it_. The menu already says the rest, in its health line, its rules lines and its mute line, so it does not say it twice. The line about Launch at login that the menu has off call is not shown while you are on call, because _May not start after a restart or log out_ says the same and more.
- **Show On-Call Check…**

Below those comes the **Snooze** item, on or off call. While you are on call its submenu says first _You are on call. A snooze quiets only the rules you ticked that make a sound and do not run a Shortcut._ See [Snooze for a meeting](#snooze-for-a-meeting).

### The On-Call Check window

**Show On-Call Check…** opens an ordinary window, titled SignalLadder On-Call Check, that lists everything SignalLadder can read about whether you are ready to be reached. It has a heading, _Nothing urgent_, _1 thing needs your attention_ or _3 things need your attention_, then one line for each finding, the urgent ones first. An urgent one has a line round it, as every fault has since 1.3, and the two notes have none. _Nothing urgent_ does not mean all is well. It means nothing SignalLadder can read needs you, and the two notes at the end, which always stand, say what it cannot read.

The urgent findings, each in words and counts and never naming a rule, an app or a Shortcut:

- Capture has not been verified yet, or the cause the health line gives.
- The sound output is muted or at zero volume, when a rule sounds.
- SignalLadder's beeps cannot be heard, because Alert volume is at zero. This is urgent whether or not a rule sounds, since the beeps are SignalLadder's own channel and not a rule's.
- Some rules are not in effect, or the whole file is not, because it could not be read or was written by a newer SignalLadder. When **Reload Rules** finds the file like that, the rules that were running keep running, and the finding says so.
- No rule is enabled, so nothing will alert you.
- A Shortcut name was not found.
- A rule has a sound or voice that cannot be played. The rule is still in effect, and plays Sosumi when it would make no sound, which you may not know as that rule's.
- SignalLadder may not start again after a restart or log out, because macOS does not report Launch at login as enabled. It says what was read: that macOS does not report it as enabled, or that it is switched off in System Settings or is waiting for your approval there, or, for a copy that cannot register, why and how to fix that. It says "may", because what it has read is only that macOS does not report the item as enabled. See [Keep it running](#keep-it-running).
- Some apps are not confirmed muted.

And the notes: that no enabled rule makes a sound or runs a Shortcut, so a match will only show the panel; that the acknowledge hotkey ⌃⌥⌘A could not be set up, when it could not, so only the panel and the menu acknowledge; that a Focus hides banners and SignalLadder cannot read whether one is on; and that a Mac that sleeps, with its lid closed or put to sleep by hand, captures nothing and SignalLadder cannot wake it. [Troubleshooting](troubleshooting.md#the-on-call-check-window-and-its-findings) says what to do about each.

Beneath most findings is a button to where it is fixed: the pane a health cause names, **Sound** for a muted output or a zero Alert volume, **Edit Rules…** for anything about the rules, **Open the Setup Guide…** for apps not confirmed muted, and **Open Focus Settings…** for the Focus note. Each only opens something. **Check Now** is the window's own button. It runs one self-test, which shows a banner, and checks everything again. It does not start the two-minute follow-up that switching on does, and it is not the window's default button, so a Return meant for something else cannot post a banner. The login finding has a button beneath it where the status allows one: **Turn on Launch at login** where it can be registered, and **Open Login Items…** where macOS says the item is switched off or is waiting for your approval. It has none for a copy that cannot register, where the finding gives the reason instead. Pressing the first registers SignalLadder and saves that you wanted it, as the switch in Settings does, and SignalLadder then reads the status again. A press that failed or changed nothing says so in a line beneath the button.

**When it opens.** At switch-on, once the self-test it starts has come back, if any finding is urgent. After that it opens by itself, with one beep, when something new turns up that the health alarm cannot see: a rule that is no longer in effect, no rule enabled, a Shortcut name that was not found, a rule's sound or voice that cannot be played, or a login item that macOS does not report as enabled. The first four are shown by a launch, a **Reload Rules** or a save, and the last by a read of the login item's status. SignalLadder makes that read whenever it asks what to tell you: when it starts, after each reload of the rules, at each health check (at least every 5 minutes while you are on call), when you switch **On Call** on, when the menu opens, when you come back to SignalLadder, when Settings is shown, after you press the switch or a button that registers, and when the check window comes to the front or is opened from the menu. So the finding can turn up at a health check with nobody at the Mac, and the beep and the window come with it. A finding that goes and comes back sounds again, and so does one already standing when you relaunch while on call. When the output becomes muted, or Alert volume reads zero, it opens with no beep, since a beep could not be heard through either. Whenever it comes to the front it brings its list up to date from what can be read at once, without running a self-test. It is never a dialog: nothing waits for you to answer it, and capture goes on behind it. How it opens over the app in front, and whether it can take a keystroke meant for something else, has not been seen on a real screen.

### What it cannot see

- **A Focus.** SignalLadder cannot read whether one is on, so no line says one is. The note says a Focus hides banners, and that letting the source app break through keeps its banners showing.
- **A Mac that is asleep.** The request not to idle-sleep stops that, and nothing else. A closed lid or a sleep you choose sleeps the Mac, and while it sleeps nothing is captured.
- **Whether you muted the source app.** The check counts the apps you have not ticked as muted, and never names them.
- **Whether macOS will start SignalLadder at the next log in.** It reads what macOS reports for the login item, and says it _may_ not start when macOS does not report the item as enabled. That is a report and not a promise either way. Read [Keep it running](#keep-it-running).
- **Whether you can hear a beep.** It reads Alert volume, and cannot tell whether you are in the room or the speaker is connected.

### Switch it off

Choose **On Call** again. Self-tests go back to every 30 minutes, the request not to idle-sleep is let go, and the check stops watching. An escalation already running carries on, since ending one would end a page you did not answer, and a snooze you started is not touched. A retry that a failed self-test promised stays.

### What has been seen of on-call mode

Seen in the app, on Developer ID builds, by the owner and the maintainer on the owner's Mac. The first three on macOS 26.7.1:

- **2026-10-02.** Capture kept running with the status menu held open and with the quit prompt up. The quit prompt, _You are on call. Quit anyway?_, was asked on a menu **Quit**. The hold against idle sleep, which has the reason _On-call mode is on_, was taken when on-call mode was switched on and released when it was switched off.
- **2026-10-02, 23:01: a real restart while on call, with no prompt showing.** SignalLadder logged the quit's reason code, 'rest', and a power-off notice 0.0 s old. It quit with no prompt and exited in 0.13 s. The on-call state was still saved after the restart, and when SignalLadder was started again it came back on call and took its hold at launch.
- **2026-10-05, 17:44: a real log out while on call, with the quit prompt already showing.** The owner chose **Quit**, and the prompt appeared. They then chose Log Out from the Apple menu and confirmed it. macOS's quit event reached SignalLadder 10 s later, and AppKit ignored it as already terminating. 13 ms after it the waiting quit was answered, by the power-off notice answering the prompt, and SignalLadder exited cleanly. It was not force-quit, and the log out was not interrupted. After logging in, macOS started SignalLadder as a login item at 17:45:27, one copy, which is not in the reopen-windows list. It came back on call, took its hold at launch and attached capture 0.8 s after launch, and the owner heard no beep at login.

Seen on macOS 27.2:

- **2026-10-13: the live check script's `--on-call` run.** Against a Developer ID build of `main` at d41dfbd (1.0.0) in **/Applications**, with the owner's approval, [`Scripts/verify-live.sh`](architecture.md#scriptsverify-livesh) was run with `--on-call` and passed 25 of 25. It chose **On Call** in the menu, and the menu showed the since-line. `rules.json` was byte for byte unchanged and `onCallSince` was written. It then switched the mode off, and the key was gone. The script refuses a Mac that is already on call, so this was a switch made for the check and not a real shift, and it reads the menu and that one saved key and nothing else of the mode.

Not seen: the check window, how it opens over the app in front, and the icon's on-call state, on a real screen; the repeating health beep and every beep at the Alert volume; the Mac kept awake on a Mac that can idle-sleep; the hold surviving an escalation ending; a shut down; a restart with the quit prompt showing; a log out with no prompt showing; the status menu holding still while it is open, and a banner captured behind it, or behind the quit prompt, being played and spoken; a Focus turning the health line; and a sleep and a wake. These live checks are still to do.

## Snooze for a meeting

A snooze quiets some rules for a while, so that a meeting is not broken into by alerts you chose to hold. It is built so that it cannot quietly swallow a page. It holds nothing unless you say so. It never holds a rule whose last step is a Shortcut, so the page that reaches your phone still goes. It never touches an alert that is already escalating. And what it held is kept, and counted in the menu, until you have seen it.

> [!NOTE]
> Snooze is built, and what it decides is tested with an injected clock. SignalLadder itself has been run with it in part: on 2026-10-05, on a build of the snooze branch, with no rule ticked, and on 2026-10-13, with the live check's own test rule held. See [What has been seen, and what has not](#what-has-been-seen-and-what-has-not). No match of a real rule was held, no **Dismiss** was pressed with a match held while the menu was open, no beep was heard, no snooze was seen to run out and no Mac slept through an end, so read the rest of this as what it is built to do and not as something seen, apart from what that section lists. [Snooze](architecture.md#snooze) in the architecture page lists the same in more detail.

### Choose the rules it may hold

In the rule editor, beneath the ladder in **Then**, **Stay quiet while I have snoozed** is off for every rule, and no preset ticks it. A snooze holds a match only when the rule has it ticked, is switched on, makes a sound or speaks (on its first alert, or on a repeat or a final alert), and does not end in a Shortcut. A caption beneath the box says what a snooze does for the rule on show, in one or more of these sentences:

| The caption says | When |
| --- | --- |
| _While snoozed, nothing this rule does will start: no sound, no panel and no escalation._ Then _A snooze never touches an alert that is already escalating._ | The box is ticked, on a rule a snooze may hold. |
| _If you tick this, then while snoozed nothing this rule does will start: no sound, no panel and no escalation._ Then the same second sentence. | The box is not ticked yet, on a rule a snooze may hold. It says what ticking would do, since nothing is held until it is ticked. |
| _This rule makes no sound, so a snooze never holds it: this box does nothing to it, and whatever else it does still happens._ | The rule makes no sound, ticked or not. |
| _A snooze never holds a rule that runs a Shortcut, so “Page me” still runs. This box does nothing while tier 4 is a Shortcut._ With _Your tick is kept if you take the Shortcut away._ added while the box is ticked. | The rule's last step is a Shortcut, ticked or not. For a Shortcut with no name yet, the clause _so “Page me” still runs_ is replaced by _even one that has no name yet_. |

The caption does not depend on the rule's **On** switch, which the editor's own line reports (_Not in effect: this rule is switched off._), so a rule that is switched off shows the same sentences it would show switched on, though a snooze holds nothing of a rule that is off.

A rule that makes no sound and runs a Shortcut is told both. The box is never dimmed, and a tick on a rule a snooze cannot hold is kept in the file, so that if you take the Shortcut away the rule is held again. A held rule is held whole: its first alert, its panel, its repeats and its last alert all stay quiet, since a caption that said otherwise would let you tick the box believing the panel still appears.

### Start one, and end one

Choose **Snooze** in the menu, then **For 15 minutes**, **For 30 minutes**, **For 1 hour** or **For 2 hours**. Choosing a length while one runs replaces the end, counted from then. Two hours is the longest, and there is no snooze with no end. **End Snooze**, in the same submenu while one runs, ends it. There is no countdown: the menu says when it ends, as a clock time.

Beside the **Snooze** item the menu has lines of its own, each one an item in the menu itself and not inside the submenu, so that none is hidden behind a click:

| The menu says | It means |
| --- | --- |
| _Snoozed until 15:30 — quiets 3 of 5 rules_ | A snooze runs until then. Of the 5 enabled rules that make a sound, a snooze may hold 3. It reads _1 of 1 rule_ for one. |
| _Still alerting: On-call mentions_ | Shown only while a snooze runs. The rules that make a sound and that a snooze does not hold, because the box is not ticked or the last step is a Shortcut: three names, then _and N more_. It is not shown when there are none. |
| _Snooze ended — you are on call_ | Switching on-call mode on ended a snooze. It stays for up to 2 hours, only while you are on call and only until you relaunch. |
| _Snooze quiets no rules yet — tick “Stay quiet while I have snoozed” on a rule that makes a sound and does not run a Shortcut_ | No rule can be held, so a snooze would do nothing. It is shown whether or not a snooze runs. |
| _6 matches held while snoozed: On-call mentions ×2, Team chatter ×4_, with **Dismiss** beside it | What snoozes held and you have not dismissed. It names your rules, three and then _and N more_, and counts matches. It is shown before, during and after a snooze. |

The menu does not change while it is open, as [Acknowledging](#acknowledging) says, so a match held while you are looking at it is on the line the next time you open the menu.

### What a held match does, and what a snooze leaves alone

- **A held match plays nothing, says nothing, shows no panel and starts no ladder.** Its Inspector row reads _Matched On-call mentions_ and, beneath it, _Snoozed — no alert_ in grey with a moon, and the menu's last-match line reads _Last match: On-call mentions at 10:10 — held while snoozed_. It is not lost, and it is not hidden: it is counted and shown, and it is not played again when the snooze ends.
- **It is counted.** It is in _Captured N notifications_ and, by rule, in the held line. The mute walkthrough still counts its app, and it does not clear, or set, the ⚠︎ line for an alert that could not play.
- **It never touches an alert already escalating.** The tiers still to come fire, a Shortcut at tier 4 included, and acknowledging stops them as it always did. A snooze is for what has not begun. A new match of a ticked rule that arrives during the snooze is held and starts no ladder.
- **It leaves every other rule alone.** A rule with no tick, and one whose last step is a Shortcut, sounds, climbs and runs its Shortcut as it always does, and is not counted. A silent rule and one with no alert were never going to sound, and are not held or counted either.
- **It never silences SignalLadder's own checks.** The self-test, SignalLadder's own banners and the health alarm are not held, so if capture stops during a snooze, the icon, the beep and the banner still come.

### The icon

While a snooze runs the icon is a moon, with the tooltip _SignalLadder — snoozed until 15:30, 3 matches held_. While what a snooze held waits for you and none runs, it is a tray, with _SignalLadder — 3 matches were held while snoozed. Click to see._ Each adds _, and you are on call_ while the mode is on. The order is a problem's slashed bell, an escalation's capsule, the moon, the tray, the on-call bell and the normal bell, and a snooze never shows the slashed bell, which means a fault. The icon's description and tooltip were read on 2026-10-05, while a snooze that had held nothing was running: _SignalLadder — snoozed until 22:41, no matches held_. The moon and the tray have not been judged at menu-bar size.

### When it ends

- **A snooze that runs out having held something beeps once,** with the Mac's alert sound, which macOS is reported to play at the Alert volume in System Settings › Sound and not at the output volume. That has not yet been heard. The moon goes, the tray comes, and the held line and **Dismiss** stay.
- **A snooze that held nothing makes no sound.** Neither does one you end with **End Snooze**, since you are looking at it, nor one that switching on-call mode on ends, though either may have held matches. What it held stays on the line.
- **A Mac that slept through the end says so as it wakes,** whether or not you are on call: the icon loses the moon then, and not at the next banner or the next time you open the menu, and if the snooze held something it beeps. A relaunch after an end that nobody heard beeps once at launch, if something was held.
- **Dismiss takes out what the line beside it showed.** A match held after you opened the menu stays for the next time. It makes no sound. An ended snooze, a relaunch and a new snooze do not clear what was held, and a new snooze adds to it.
- **Quitting does not ask about a snooze.** A snooze is saved, so relaunching before its saved end restores it. While SignalLadder is not running nothing is captured at all, as at any other time.

### On call

Switching **On Call** on ends a snooze that is running, keeps what it held, makes no sound and says so. You can start a snooze while you are on call, and its submenu then says _You are on call. A snooze quiets only the rules you ticked that make a sound and do not run a Shortcut._ It does not say it quiets every rule you ticked, because a ticked rule that makes no sound, or whose last step is a Shortcut, is never held. Switching **On Call** off never touches a snooze.

### How the end is judged, and what is saved

The end is compared with the clock each time it is read, and not only when a timer fires, so a timer that never fired cannot leave SignalLadder quiet. It is never later than 2 hours from now, and it is cut to a deadline in awake time that is not saved, so a clock set back an hour does not stretch a 15-minute snooze. A sleep stops awake time, and a snooze across one is governed by its saved end. After a relaunch only the saved end and the 2 hours apply.

Two values are saved in SignalLadder's preferences, `snoozeUntil` and `snoozeHeld`. The first is the end, as a time. The second is how many matches were held for each rule, as whole numbers keyed by the rule's id, with the time of the first and how many are not yet announced. Neither holds a rule's name, an app's name or any notification text: [Privacy](privacy.md) has the detail, and [Starting over](troubleshooting.md#starting-over) how to clear them. The name on the line is looked up from your rules when the menu is drawn. A rule that has no `id` in the rules file gets a new one each time the rules load, so after **Reload Rules** or a save its count may read _a rule that cannot be found by its id_. The count is kept and shown, and only the name cannot be. A saved record that cannot be read is said to have existed: _Some matches were held while snoozed and their record could not be read_.

### What has been seen, and what has not

Seen in the app on 2026-10-05, on macOS 26.7.1, at 22:26, on a Developer ID build of the snooze branch run from **/Applications**, with no rule ticked:

- The menu showed **Snooze** under **On Call**, with its four lengths. Since no rule was ticked, it also showed _Snooze quiets no rules yet — tick …_.
- A 15-minute snooze started from the menu saved an end exactly 15 minutes later.
- The icon's description and tooltip read _SignalLadder — snoozed until 22:41, no matches held_.
- The menu read _Snoozed until 22:41 — quiets 0 of 10 rules_ and _Still alerting: …_, with three names and _and N more_.
- The submenu gained **End Snooze**. Choosing it took the saved end away, and the icon went back to normal.
- The rule editor showed **Stay quiet while I have snoozed**, unticked and usable, with its accessible label and the caption for a box not yet ticked on a rule a snooze may hold.

Seen in the app on 2026-10-13, on macOS 27.2, against a Developer ID build of `main` at d41dfbd (1.0.0) in **/Applications**, with the owner's approval, by the live check script ([`Scripts/verify-live.sh`](architecture.md#scriptsverify-livesh)) run with `--snooze`, which passed 29 of 29:

- It put a rule of its own first in `rules.json`, one that makes a sound and has **Stay quiet while I have snoozed** set, chose **Reload Rules**, and chose **Snooze** and then **For 15 minutes**. The menu showed a snooze running.
- It posted one banner with a title no real page has. The menu then showed that one match held while snoozed, by the rule's name and a count of 1, and nothing was escalating.
- It chose **End Snooze**, pressed **Dismiss** on that line, and put `rules.json` back byte for byte.

The owner had no rule ticked for a snooze, so none of theirs was quieted. The rule and the banner were the script's own, so this was not a rule of a real shift and not a real page.

What is tested is what it decides: which rules are held, the clock and its limits, what is saved and read back, when it beeps, the pipeline's gate, the menu's lines and their order, the editor's caption and the icon's two states, with an injected clock and closures that stand in for the screen, the beep and the preferences. Not seen: a held match of a rule that someone ticked in the editor; the held match's Inspector row; **Dismiss** pressed with a match held while the menu was open, where the script pressed it after the snooze had ended; the beep when a snooze that held something runs out, and that it follows Alert volume; a snooze running out, a real sleep through an end and the beep on waking; a relaunch in the middle of a snooze, and what the preferences hand back for the two keys, of which only the saved end was seen, written and taken away; on-call mode switched on during a snooze; the box ticked in the editor; the moon and the tray at menu-bar size and in dark mode; how VoiceOver reads the items and the editor's caption; a held match on macOS 14, 15 or 26, and anything else of it on macOS 14 or 15. These live checks are still to do.

## Keep it running

SignalLadder alerts you only while it is running. It does not start itself unless you switch on Launch at login, so a restart or a log out leaves it off until you start it. That holds on call too. SignalLadder saves that you are on call and comes back on call when you start it, but unless macOS starts it for you, after a restart or a log out nothing is watching until you start it.

1. **Start it at login.** Choose **Settings…** in the menu (its shortcut is ⌘,, which has not been pressed yet) and switch on **Launch at login** in the window titled SignalLadder Settings. Run the copy in **/Applications**, or in **~/Applications**, which SignalLadder treats the same way and which has not been tried. A copy that has never registered and runs from anywhere else, `build/` included, gets a dimmed switch, and the window says why. Switching it on asks macOS to start SignalLadder when you log in, and macOS lists it in **System Settings › General › Login Items** (called Login Items & Extensions on newer versions of macOS), where you can switch it off too. Switching it off in Settings asks macOS to remove it. SignalLadder never switches Launch at login on for you, and never switches it back on after you switch it off. It asks macOS only when you press the switch or a button. The Setup Guide's last step is another place to press: it shows the choice already ticked where registering can succeed, and **Continue** with it ticked registers it, as the switch does, while **Skip**, or **Continue** with the box unticked, registers nothing.

   The sentence under the switch says only what macOS reports:

   | Settings says | It means |
   | --- | --- |
   | _macOS reports that SignalLadder is set to start when you log in._ | macOS reports the login item as enabled. The switch is on. This is the only sentence that says it is on. |
   | _macOS does not report SignalLadder as set to start when you log in._ | The switch is off, and you can switch it on. |
   | _You switched this on, but macOS does not report it as enabled. SignalLadder does not switch it back on by itself._ | You switched it on, and macOS does not report it enabled now. The menu has its one line about it, above **Settings…**. Look in Login Items to see what is listed. |
   | _Launch at login is switched off in System Settings, or is waiting for your approval there._ | The switch is dimmed. **Open Login Items…** opens System Settings where you decide, and **Switch on again** asks macOS to register SignalLadder again. What macOS reports for an item switched off there has not been seen. |
   | _Launch at login is not offered from where this copy of SignalLadder is running. Move SignalLadder to Applications, then open that copy._ | The switch is dimmed. A copy macOS runs from a temporary place of its own says _macOS is running this copy of SignalLadder from a temporary location, so Launch at login is not offered._ and then the same move. |

   A press that failed or changed nothing says so beneath the switch, in words such as _macOS needs your approval before SignalLadder can start at login. You can give it in Login Items, in System Settings._, _macOS did not accept this copy's signature, so Launch at login could not be switched on._ and _macOS still does not report Launch at login as enabled. You can look in Login Items, in System Settings._ An error SignalLadder has no words for is shown with its code. Whatever a press said, Settings then reads the status again, and shows that.

   **If you added SignalLadder to Login Items by hand.** Earlier versions of this page told you to. On macOS 26.7.1 an entry added by hand read as enabled, so Settings, which shows what macOS reports, shows Launch at login as on for it, and switching it off removes it. You do not need to remove it first, and Settings does not ask you to. That was measured with a stand-in app, not with SignalLadder, and it has not been seen on macOS 14 or 15. If one of those does not report your entry as enabled, Settings shows Launch at login as off, and while you are on call the check says SignalLadder may not start again, though your entry may still start it. Look in System Settings › General › Login Items to see what is listed.

   **What has been seen, and what has not.** All of it on 2026-10-05, on macOS 26.7.1, on Developer ID builds. A build of SignalLadder run from `build/` opened Settings from **Settings…**. It showed the switch dimmed and off, the sentence _Launch at login is not offered from where this copy of SignalLadder is running. Move SignalLadder to Applications, then open that copy._ and the version line, and the menu had **Settings…** before **Quit SignalLadder** and no Launch at login line, since it had never been switched on. From a copy in **/Applications** the owner switched Launch at login on, at 15:49:40, and macOS registered it: its background-task record read app, enabled, allowed and notified, and capture stayed healthy. After a log out that evening, macOS started SignalLadder as a login item at 17:45:27, one copy, which is not in the reopen-windows list. It came back on call, took its hold at launch and attached capture 0.8 s after launch, and the owner heard no beep at login: see [What has been seen of on-call mode](#what-has-been-seen-of-on-call-mode). Replacing the bundle in place, as an update does, kept it registered, which was seen twice that evening. The same day, what macOS reports for a login item was read with a stand-in app that had its own bundle identifier, was signed with the same Developer ID and the Hardened Runtime, and read the status on the main thread:

   - A copy that had never registered read as not found, in **/Applications** and outside any Applications folder.
   - An entry added by hand in System Settings › General › Login Items, with the **+** button, read as enabled. Unregistering succeeded against it, the status went to not registered and the entry left Login Items. A second unregistering succeeded with no error.
   - Registering succeeded and read as enabled, with one entry. A second registering succeeded with no error and made no second entry.
   - A read took 10 to 21 ms when reads were spread out and 2 to 3 ms back to back.

   Not seen: a copy in **~/Applications** registering, the switch in SignalLadder's own Settings turned off, the window in dark mode, pressing ⌘, in either menu, selecting and copying the version line, the on-call finding and its button on screen, a copy macOS runs from a temporary location, the errors macOS can give for a request (3, 6, 11 and 12), a status of needing approval, registering on top of an entry added by hand, and any of it on macOS 14 or 15. Settings was also seen on macOS 27.2: on 2026-10-12, on a Mac that already had Launch at login on, and on 2026-10-13 as a window with its title, and no more. See [What has been seen of the Setup Guide](#what-has-been-seen-of-the-setup-guide). On 2026-10-14 Launch at login stayed registered there when the copy in **/Applications** was replaced in place, as [Updating](#updating) says. Registering, a login and an update from one release to the next were not seen there.

   SignalLadder has no guard against a second copy running. At the one log in seen, macOS started one copy. With Launch at login on, whether a copy you open by hand runs beside the one macOS started has not been measured, so check Activity Monitor if you open one.

2. **Glance at the health line.** Open the menu now and then. _Working — verified 3 min ago_ is what you want. The age matters: a self-test runs every 30 minutes, or every 5 while you are on call, so a number much above that means one did not run, and past about 31 minutes (6 on call) the line reads _Unverified — last verified 34 min ago_.

   ![The SignalLadder menu with on-call mode on: On Call ticked with the lines under it, then the capture count, the rules in effect, the last match, Settings… and Quit SignalLadder](assets/screenshots/menu.png)

   The picture is the menu, opened by a right-click on the icon or a click holding Option or Control. It shows on-call mode on, since 09:00, with the self-test running and the Mac kept awake. So under **On Call** are the lines the menu adds while you are on call: since when and how often the self-test runs, that the Mac is being kept awake, two standing warnings (a Focus hides banners, and a Mac that sleeps captures nothing) and **Show On-Call Check…**. Off call, **On Call** is unticked and has none of those lines under it. The picture is drawn from SignalLadder's own menu text with made-up values; it was not captured from a running copy. It was drawn before the **Snooze** item was built, so it does not show it: in the app, **Snooze** comes after the last of the On Call lines, and above the capture count. It shows no setup line either, which comes beneath the health line and its cause while setup is not finished (see [The Setup Guide](#the-menus-line-and-settings)).

3. **Notice the alarms.** When capture or the self-test fails, SignalLadder tells you three ways, so no single fault silences all of them: the bell changes to the slashed one and stays that way, the Mac beeps, and a banner appears once if SignalLadder's own banners can still be shown. Off call it beeps once. While you are on call it keeps beeping while the fault stands: six more times 5 minutes apart, then every 30 minutes. Off call, a rules-file problem, a sound that could not play, a Shortcut that could not run or a Shortcut name that was not found changes the bell and the menu and does not beep. While you are on call, a rules file or rule that is not in effect, no rule enabled, a Shortcut name that was not found, or a login item that macOS does not report as enabled, gives one beep when it is new and opens the check window ([the On-Call Check window](#the-on-call-check-window) says when). A sound that could not play and a Shortcut that could not run still do not beep.

4. **Quit and relaunch from the menu.** **Quit SignalLadder** (⌘Q) is at the bottom, after **Settings…**. If you have an unsaved rule draft it asks whether to save it first, and if an escalation is still listed, or you are on call, it asks whether to quit anyway. That question is not asked at a log out, a restart or a shut down, but the unsaved-draft question still is, and it holds one until you answer it. Alerts stop while it is quit, and on-call mode is still on when you start it again.

### Updating

There is no updater. Every build of 1.3.0 says 1.3.0, so the version number alone does not tell a new copy from a stale one. To tell which build is running, open **Settings…**: the line at the foot of the window names the version, the commit the build was made from and the date, such as _Version 1.0.0 (1.0.0), built from a6de31b on 14 Oct 2026_, which is what the 1.0.0 download says. The number in brackets is the build number, which is 1.0.0 too. A build made from the source since 1.0.0 names the build number only when it differs from the version, so it leaves the bracket out and reads _Version 1.0.0, built from_ and then the commit and the date. It adds _with local changes_ after the commit for a build made from an edited tree, and says _The commit it was built from was not recorded._ for a build made outside a git checkout. A copy you meant to replace shows an older commit or date. The line is built so that you can select it and copy it, which has not been tried. A new file that git does not track yet is not counted as a change, so a line without _with local changes_ is no claim that the build is exactly that commit. The line was seen on 2026-10-05 on macOS 26.7.1, in a build run from `build/` that read _Version 0.1.0 (1)_. On 2026-10-13, on macOS 27.2, the copy in `/Applications` built from `5611934` showed _Version 1.0.0 (1.0.0), built from 5611934 on 13 Oct 2026_. On 2026-10-14, on macOS 27.2, the released 1.0.0 in `/Applications` showed _Version 1.0.0 (1.0.0), built from a6de31b on 14 Oct 2026_. Later that day, on macOS 27.2, a build of `main` that replaced it showed _Version 1.0.0, built from 0b378c0 on 14 Oct 2026_, which is the first time the line without the bracket was seen in the app.

#### If you installed the download

**Hear of a new version.** SignalLadder makes no network connection, so it never checks for one and cannot tell you. On GitHub, choose **Watch › Custom › Releases** on [the repository](https://github.com/JWhite212/SignalLadder), which needs a GitHub account. Or add the releases feed, `https://github.com/JWhite212/SignalLadder/releases.atom`, to any feed reader, which does not. Each release's notes say what changed.

**Look for one yourself.** Open **Settings…** and press **Latest Release on GitHub…**, beneath the version line. It opens [the latest release](https://github.com/JWhite212/SignalLadder/releases/latest) in your browser, and you compare the version there with the line. SignalLadder checks nothing: your browser makes the connection, and the address carries nothing about your Mac or the build. The button was seen working on 2026-10-14, on macOS 27.2. Pressed through the Accessibility API, it brought Chrome, the default browser, to the release page for SignalLadder 1.0.0, which is where that address leads. No connection by SignalLadder was seen before or after the press, and no dialog appeared. It has not been clicked with a mouse, and it has not been seen on macOS 14 or 15, in dark mode, or with a browser other than Chrome.

**Replace your copy**, off shift, since nothing is captured while SignalLadder is quit:

1. Download the new DMG from [the latest release](https://github.com/JWhite212/SignalLadder/releases/latest). It runs on Apple silicon only.
2. Quit SignalLadder from its menu. If you are on call or an escalation is listed, it asks first.
3. Open the DMG, drag SignalLadder onto the Applications folder beside it, and choose **Replace** when Finder asks.
4. Eject the DMG and open SignalLadder from **/Applications**. Do not open the copy on the disk image or one left in Downloads: that makes a second copy, and which of two copies macOS starts at login has not been seen.
5. Open **Settings…** and read the version line, which should name the new version, and the Launch at login sentence.

Your rules and sounds live outside the app, in `~/Library/Application Support/com.jamiewhite.signalladder/`, and your settings in `~/Library/Preferences/com.jamiewhite.signalladder.plist`, so replacing the app does not touch them. Every release is signed with the same Developer ID, so the Accessibility grant should carry over. That has not yet been seen on an update from one release to the next, because 1.0.0 is the first release with a download. Launch at login stayed registered when the bundle was replaced in place, which was seen twice on 2026-10-05, on macOS 26.7.1, with builds made from the source.

On 2026-10-14, on macOS 27.2, the released 1.0.0 in **/Applications** was replaced in place by a Developer ID build of `main`, made from the source and copied over it with `ditto`. SignalLadder was quit for about 3 seconds. Afterwards the menu's health line read _Working — verified just now_, so the Accessibility grant had carried over, and no Setup Guide window opened. Settings showed Launch at login on, with _macOS reports that SignalLadder is set to start when you log in._ So Launch at login stayed registered across a replacement in place on macOS 27.2 as well. That was a build of the source copied over a release. It was not the steps above, one release dragged over another from a DMG in Finder, and those have still not been seen.

#### If you installed it with Homebrew

Hear of a new version as above. Then, off shift:

```sh
brew update
brew upgrade --cask signalladder
```

Homebrew quits SignalLadder before it replaces the app, and `brew uninstall --cask signalladder` quits it too. If you are on call or an escalation is listed, SignalLadder asks first, as it does for a Quit from its menu. Open SignalLadder from **/Applications** afterwards and read the version line in **Settings…**. Your rules, sounds and settings are kept, as for the download. An upgrade from one version to the next has not been tried yet: only 1.0.0 is in [the tap](https://github.com/JWhite212/homebrew-signalladder).

#### If you built it from source

To move to a newer version, pull the changes, build again with the same identity, quit the running copy and replace it:

```sh
git pull
SIGNALLADDER_IDENTITY=<your 40-character SHA-1> ./Scripts/make-app.sh release
```

Then move the old **/Applications/SignalLadder.app** to the Bin, copy the new **build/SignalLadder.app** into **/Applications**, and launch it. SignalLadder has no guard against a second copy running, so quit the old one first. Launch at login stayed registered when the bundle was replaced in place, which was seen twice on 2026-10-05, on macOS 26.7.1. The steps used on those two occasions were not recorded, and may not have been the ones above. It stayed registered again on 2026-10-14, on macOS 27.2, when a build was copied over the copy in **/Applications** with `ditto`, which is not the steps above either: see [If you installed the download](#if-you-installed-the-download). Open **Settings…** after an update all the same and read what it says. Your rules and sounds live outside the app, in `~/Library/Application Support/com.jamiewhite.signalladder/`, and a rebuild does not touch them. With the same signing identity the Accessibility grant survives the rebuild. That is the point of the identity, and it has been checked with Developer ID signing only. On a Mac that already has Accessibility and has not begun the guide, the replaced copy does not open the Setup Guide by itself, which was seen once, on 2026-10-12, on macOS 27.2: see [The Setup Guide](#the-setup-guide).

## Next

- [Rules format](rules-format.md): every key, operator, alert and error message, for writing rules by hand.
- [Troubleshooting](troubleshooting.md): nothing captured, no sound, two sounds at once, and other symptoms.
- [Privacy](privacy.md): what SignalLadder reads, what it stores, and the permissions it asks for.
