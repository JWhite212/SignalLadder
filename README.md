<p align="center">
  <img src="docs/assets/logo.svg" width="128" height="128" alt="SignalLadder">
</p>

<h1 align="center">SignalLadder</h1>

<p align="center">
  <strong>Hear the one alert that matters.</strong><br>
  A macOS menu-bar app that reads your notifications and sounds, or speaks, only for the ones your rules pick out,<br>
  so the page you are waiting for never drowns in channel chatter.
</p>

<p align="center">
  <a href="https://github.com/JWhite212/SignalLadder/actions/workflows/ci.yml"><img src="https://github.com/JWhite212/SignalLadder/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111111?logo=apple&logoColor=white" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Mac-Apple%20silicon%20only-111111" alt="Apple silicon Macs only">
  <img src="https://img.shields.io/badge/Swift-6%20toolchain-F05138?logo=swift&logoColor=white" alt="Built with a Swift 6 toolchain">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-GPL--3.0-2F6FEB" alt="Licence: GPL-3.0"></a>
  <a href="https://github.com/JWhite212/SignalLadder/releases/latest"><img src="https://img.shields.io/badge/release-1.3.0-2E7D32" alt="Release: 1.3.0"></a>
</p>

<p align="center">
  <a href="#getting-started">Get started</a> ·
  <a href="docs/rules-format.md">Write rules</a> ·
  <a href="docs/privacy.md">Privacy</a> ·
  <a href="docs/troubleshooting.md">Troubleshooting</a> ·
  <a href="#roadmap">Roadmap</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-dark.png">
  <img src="docs/assets/hero.png" alt="The SignalLadder rule editor showing a rule for production incidents with its conditions, the notifications it matches and an On call ladder drawn as four tier capsules; the Inspector listing recent notifications with what each one set off; and, under a menu-bar icon that reads 3 04/20, the popover with the escalating alert, Acknowledge, capture health, on-call mode, the rules in effect and its commands">
</picture>

> [!NOTE]
> SignalLadder 1.3.0 is out, as a signed and notarised download on [the Releases page](https://github.com/JWhite212/SignalLadder/releases/latest), and you can still [build it from source](#getting-started). Everything described on this page is built. Where it has not been seen working in the app, the page says so, and anything that is not built is marked as planned.

## Why SignalLadder

If you are on call, you have probably missed a page because it sounded exactly like the forty channel messages before it. Chatty apps teach you to tune their sound out, and the one alert that matters gets tuned out with the rest.

SignalLadder gives that one alert a voice of its own. It watches the notification banners macOS shows, checks each against your rules, and plays a distinct sound or speaks a line only when a rule matches. Everything else stays quiet.

It **replaces** an app's sound rather than adding another one. You switch off the chatty app's own notification sound in System Settings, and SignalLadder becomes its only voice: silent by default, and heard only when one of your rules earns it. Adding a louder sound on top of a firehose would only make the problem worse.

Every feature is judged by one question: **does it help you not miss the critical one?**

## How it works

```mermaid
flowchart LR
    A["A notification banner<br/>appears on screen"] --> B["SignalLadder reads it<br/>through Accessibility"]
    B --> C{"Your rules, top to bottom:<br/>the first match wins"}
    C -- "a rule with an alert" --> D["A sound, a spoken line,<br/>or both"]
    C -- "a rule with a ladder that is<br/>already running for it, and not held" --> J["Joins that escalation: one more match<br/>counted, and no new ladder"]
    C -- "a ticked rule that makes a sound<br/>and runs no Shortcut,<br/>while a snooze runs" --> H["Held: nothing plays or starts,<br/>and the row says so"]
    C -- "a silent rule" --> E["Claimed, and kept quiet"]
    C -- "no match" --> F["Nothing plays"]
    D --> G["Recorded in the Inspector"]
    J --> G
    H --> G
    E --> G
    F --> G
```

1. **It reads banners.** SignalLadder reads the text of each banner from Notification Centre through the macOS Accessibility API. It only reads. It never clicks, dismisses or replies.
2. **Your rules decide.** A rule matches on the app, title, subtitle, body or the banner's whole text, using _is_, _is not_, _contains_ or a pattern with `*` and `?`, combined with _all of_, _any of_ and _not_. Beside the text, a rule can ask about the time of day on chosen days, whether the screen is locked, and how often the app is sending. Rules are checked in order and the first enabled match wins.
3. **The alert plays.** The alert can be one of the 14 macOS sounds or your own file, which **Add Sound…** in the rule editor copies in and checks, level-matched so every sound peaks at the same level at the same setting. It can also speak a line such as _"Microsoft Teams: #prod-payments"_ in a voice you choose. A silent rule claims a notification so that no broader rule below it can sound.
4. **It can keep going until you answer.** A rule can escalate. If you have not acknowledged the alert, SignalLadder can show a panel over your other windows, repeat an alert on a timer and, as a last resort, run a Shortcut you choose. Acknowledging stops whatever is still to come. A burst of matches for one rule is one escalation, with one panel row and one count, and not one escalation for each match. The rule editor sets it up from four presets or step by step, and [Escalation](docs/rules-format.md#escalation) explains the file it writes.
5. **It checks itself.** Every 30 minutes, or every 5 while you are on call, SignalLadder sends itself a silent test banner and makes sure it can read it back. The menu always says how recently that worked. If capture has stopped, it tells you in three separate ways.
6. **It can tighten up while you are on call.** The menu's **On Call** switch is for the hours when you are the one who must be reached. SignalLadder then checks itself every 5 minutes, keeps beeping while a fault stands, asks macOS not to let the Mac idle-sleep and lists what it cannot see, such as a Focus or a Mac that is asleep. It also says when macOS does not report Launch at login as enabled, since a restart may then leave nothing watching. See [On-call mode](docs/getting-started.md#on-call-mode).
7. **It can stay quiet for a meeting, for the rules you choose.** The menu's **Snooze** item holds, for 15 minutes to 2 hours, the matches of the rules you ticked **Stay quiet while I have snoozed** on. It never holds a rule that runs a Shortcut, and it never touches an alert already escalating, so the page that reaches your phone still goes. What it held is counted in the menu until you dismiss it, and the Mac beeps once when a snooze that held something runs out. See [Snooze for a meeting](docs/getting-started.md#snooze-for-a-meeting).
8. **It can walk a new install through setup.** On a new install the **Setup Guide** opens by itself and explains each step before it asks for anything: Accessibility, notifications, proving that SignalLadder can read, a first rule, muting the source app, your Focus settings and keeping SignalLadder running. Nothing asks macOS for a permission until you press that step's button. See [The Setup Guide](docs/getting-started.md#the-setup-guide).

## Features

**Rules you can prove before you trust them**
- Choose **Make a Rule from This…** on any notification in the Inspector to start a rule from what the app actually sent.
- As you edit, every rule is tried against the notifications SignalLadder is holding, up to the last 50: _In this draft: matches 2 of the last 9 notifications._
- It shows which rule higher in the list would take a notification first, and offers to move yours above it.
- Nothing takes effect until you save, and the editor says so in words.
- **Add Condition on…** adds what the text cannot say: **Time of Day** on chosen days, **Screen Lock**, and **How Often the App Is Sending**, such as at least 5 in the last 10 minutes. The Inspector shows what was true when each notification arrived, and the dry run tries a rule on that.

**Alerts you can tell apart**
- Sounds: the 14 macOS sounds, or your own AIFF, WAV, CAF, MP3 or M4A files up to 30 seconds long.
- **Add Sound…** takes a file you choose or drop, checks that it is audio that can be played, is not silent and is not too long, and copies it into your sounds folder. A file that fails is not kept, and the editor says why.
- Level matching brings every sound to the same peak level at 0 dB, so the sound you pick doesn't decide how loud the alert is. A very quiet file is boosted by 24 dB at most. Gain runs from −40 to +12 dB, with a limiter so nothing clips.
- Spoken alerts come from a template built with `{app}`, `{title}` and `{body}`, in any installed voice, with its own rate, pitch and gain. They can play on their own or after a sound.
- **Test Sound** and **Test Speech** let you hear an alert before it happens for real. Test Speech reads a made-up notification, never a real one.
- One alert plays at a time, so two alarms never sound over each other.

**Alerts that keep going until you answer**
- A rule can escalate. After its alert come up to three more tiers, each optional and each on its own timer, counted from the match: a panel on screen, an alert repeated, and a last alert or a Shortcut you choose, for example to reach your phone. [How to write one](docs/rules-format.md#escalation).
- In the rule editor, **If I don't acknowledge** sets one up: Off, Gentle, On call or Wake me, with a sentence beneath that says in words what the ladder does, and the four tiers as capsules beneath it, each opening its own controls. Turning Off over a ladder that holds a Shortcut asks first. **Test Shortcut** runs the Shortcut you named, with a test notification, so you find out before an incident whether its name is right. Beneath the ladder, **Stay quiet while I have snoozed** lets a snooze hold the rule, with a caption that says what it does for that rule: see [Snooze for a meeting](docs/getting-started.md#snooze-for-a-meeting). These controls, as they are drawn since the ladder became four capsules, have been seen in a window drawn by the editor's own code and have not been opened in the app itself. Their live checks are still to do. What has been seen of the snooze switch is under [What it can't do (yet)](#what-it-cant-do-yet).
- The panel is a borderless window that stays over every app and every Space, full-screen apps included. It does not take focus from the app you are in. Over full-screen apps and other Spaces, that was seen in a test program on macOS 26.7, and has not yet been checked in the app itself.
- Acknowledge from the panel, from the top of the menu or with ⌃⌥⌘A. Acknowledging stops every tier still to come.
- Repeats stop after 20 repeats or ten minutes, whichever comes first, unless you set other limits. The panel and the Inspector say when they have stopped.
- The panel and the menu name the rule, never what the notification said.
- A repeat, a last alert or a Shortcut that fails is reported the way a failed first alert is: a line in the menu and the slashed bell. A failed Shortcut stays reported until that same Shortcut starts again, from an escalation or from **Test Shortcut**, and no other Shortcut clears it.
- While a tier is still to come, or a page is owed to a match that joined a burst, SignalLadder asks macOS not to let the Mac sleep on its own. It does not keep the display awake. That request has not yet been tested on a Mac that can sleep. While you are on call it makes a separate request of the same kind for as long as the mode is on.
- While the menu is open it does not change under the pointer: a banner that arrives then shows at once on the panel and the icon, and the menu lists it the next time you open it. The menu's **Acknowledge** acts on the alerts it listed when you opened it. One that began while the menu was open keeps escalating until you acknowledge it, and so does one that a match joined while the menu was open. The hotkey acts on everything listed, including both, and a panel row's button acts on its own escalation. That is tested, and a real menu was held open in a test program. In the app itself, capture was seen running behind a held menu on 2026-10-02, but the menu holding still has not been seen.

**A popover on a click, the menu on a right-click**
- A click on the menu-bar icon opens a popover, navy whatever the Mac's appearance. While anything is escalating it begins with a block for each alert in its tier's colour, up to three, and one **Acknowledge**. Then come the menu's own lines under the headings _Capture_, _On call and snooze_ when it has lines, _Rules_ and, when Launch at login needs saying, _Settings_, then three tiles, **Inspector** (⌘I), **Rules** (⌘E) and **Snooze**, and the commands: **On Call**, **Show On-Call Check…** while you are on call, **Open Rules File in Text Editor…**, **Reload Rules**, **Settings…** and **Quit SignalLadder**.
- The menu is still there and is unchanged: right-click the icon, or click it holding Option or Control. What this page says the menu shows, the popover shows too, since it is made from the same lines. The list of apps to mute is in the menu only.
- While an alert escalates the icon is a capsule in the tier's colour, amber for tier 1, orange for tier 2 and red for tiers 3 and 4, holding the tier's number and the repeats, as _3 04/20_. A problem still outranks it: while one stands the icon is the slashed bell and not the capsule. A row whose Shortcut failed, or that the Mac slept through, has no tier's colour on the panel or in the popover: it has a white line round it.
- On macOS 26 and later the popover and the panel are drawn on glass under a wash of navy. On macOS 14 and 15, and with **Reduce transparency** or **Increase contrast** switched on, they are solid navy.
- The popover has been opened in the app, on macOS 27.3 on 2026-11-26: it opened on glass with no control holding the keyboard, Tab went to its two tiles in turn, and Esc closed it. VoiceOver in it is unseen. The capsule and the panel as it is now drawn have been seen only in windows drawn by their own code, and not in the app itself.

**On-call mode**
- The **On Call** item in the menu switches it on, and the menu says since when (_On call since Mon 09:00_), so a switch you forgot is there to be seen. The date is saved, so the mode is still on after a relaunch, and it never switches itself off. After a real restart, on 2026-10-02, it was still on when SignalLadder was started again.
- The self-test runs every 5 minutes in place of every 30, so a stopped capture shows sooner. Each self-test is a real banner on whatever your screen shows, about 12 an hour.
- The health beep does not stop at one. While a fault stands it beeps at once, then six more times 5 minutes apart, then every 30 minutes for as long as the fault stands. Capture that stays unverified for 10 minutes counts as a fault, and so does capture still unverified 2 minutes after the Mac wakes. A self-test also runs when the Mac wakes. The beeps are the Mac's alert sound, which macOS is reported to play at the Alert volume in System Settings › Sound and not at the output volume. That has not yet been heard.
- SignalLadder asks macOS not to let the Mac idle-sleep for as long as the mode is on. That costs battery and a closed lid still sleeps the Mac. On 2026-10-02 the request was seen taken at switch-on and released at switch-off. It has not yet been tested on a Mac that can sleep.
- **Show On-Call Check…** opens a window that lists what SignalLadder can and cannot see: a rule that is not in effect, no rule enabled, a Shortcut name that was not found, a muted output, an Alert volume of zero, a login item macOS does not report as enabled, an acknowledge hotkey that could not be set up, and two standing notes about a Focus and a sleeping Mac. It opens by itself when something new turns up.
- While you are on call, the check says when macOS does not report Launch at login as enabled: _SignalLadder may not start again after a restart or log out._ It says "may", because what it has read is only that macOS does not report the item as enabled. The finding is urgent, so the window opens and one beep sounds when it turns up, and it does not repeat while it stands. Beneath it the window has the button that fits: **Turn on Launch at login**, or **Open Login Items…** when macOS says the item is switched off or is waiting for your approval. A copy that cannot register gets the reason and no button. Nothing is switched on except by your own press.
- The menu-bar icon has an on-call state, and quitting asks first while you are on call. The question was seen asked on a menu Quit on 2026-10-02. It is not asked at a log out, a restart or a shut down. A real restart with no prompt showing, on 2026-10-02, quit without one. At a real log out, on 2026-10-05, with the prompt already showing, the system's power-off notice answered it and SignalLadder exited cleanly. A shut down has not been seen, with the prompt showing or without it, and nor has a restart with the prompt showing or a log out with no prompt showing.
- Built and tested, and seen in the app in part: on 2026-10-02 and 2026-10-05, on macOS 26.7.1, and on 2026-10-13, on macOS 27.2, when the live check (`Scripts/verify-live.sh`, a developer tool) switched it on and off. See [On-call mode](docs/getting-started.md#on-call-mode) and [What it can't do (yet)](#what-it-cant-do-yet) for what was seen and what is still to check live.

**Snooze for a meeting**
- The **Snooze** item in the menu, beneath **On Call**, quiets the rules you chose for **15 minutes**, **30 minutes**, **1 hour** or **2 hours**. Two hours is the longest, there is no snooze with no end, and choosing a length again replaces the end, counted from then. **End Snooze** ends it early.
- A snooze holds nothing unless you say so. In the rule editor, **Stay quiet while I have snoozed**, beneath the ladder, is off for every rule, and no preset ticks it. Ticked, it holds a rule only if the rule makes a sound or speaks and its last step is not a Shortcut. The page that reaches your phone is a Shortcut, so a snooze never holds it, whatever the box says, and the caption under the box says which of this applies to the rule on show.
- A held match plays nothing, shows no panel and starts no ladder, and the whole rule is held, its ladder included. It is not lost: it is counted and shown, and it is not played again when the snooze ends. Its Inspector row reads _Matched On-call mentions_ and _Snoozed — no alert_, the menu's last-match line says _held while snoozed_, and the menu counts it by rule name until you press **Dismiss**: _6 matches held while snoozed: On-call mentions ×2, Team chatter ×4_. A count is of matches, and no notification text is in it or is saved.
- A snooze never touches an alert that is already escalating, which is still stopped by acknowledging it. Nor does it touch SignalLadder's own self-test or its health alarm, so a snooze does not stop SignalLadder telling you it cannot see.
- When a snooze that held something runs out, the Mac beeps once, which is the Mac's alert sound, and the summary stays until you dismiss it. A snooze that held nothing, and one you end from the menu, make no sound. A Mac that slept through the end says so when it wakes. macOS is reported to play that sound at the Alert volume in System Settings › Sound and not at the output volume. That has not yet been heard.
- The menu-bar icon is a moon while a snooze runs and a tray while something it held waits for you and no snooze runs. A problem's slashed bell and an escalation's capsule outrank both, and both outrank the on-call bell. What a snooze held, and the end of the snooze, are saved, so a relaunch keeps them.
- Switching on-call mode on ends a snooze, keeps what it held and says so. You can start a snooze while you are on call, and its menu then says which rules it quiets.
- Built and tested, and seen in the app in part. On 2026-10-05, on macOS 26.7.1, no rule was ticked and nothing was held. On 2026-10-13, on macOS 27.2, the live check's own rule, which has the box ticked, held a match. See [What it can't do (yet)](#what-it-cant-do-yet) and [Snooze for a meeting](docs/getting-started.md#snooze-for-a-meeting) for what was seen and what has not been.

**One escalation for a burst of matches**
- A match for a rule joins the escalation already running for it, so a burst is one panel row, one count, one ladder and one Shortcut page. It joins while that escalation's repeat is still going, however long the burst lasts. For a ladder with no repeat, it joins when it comes within 60 seconds of the escalation's last match, and a match after a longer quiet begins a new escalation. A rule with no ladder is not joined: each of its matches plays its own alert, except that it plays nothing while a page is sounding.
- The row, the menu and the Inspector count the matches: _On-call mentions_ with _since 10:42 — 7 matches — repeat 03/20_ beneath it and a large 3 beside it on the panel, _3 alerts escalating (14 matches)_ in the menu, and _Escalating — 7 matches — reached tier 3 — repeated 3 of 20_ on the Inspector row that began it. A count is of matches and never of messages, because capture can read one banner twice, and it holds no notification text. Nothing is saved: the count lives in memory.
- A joined match plays its own alert, its spoken line included, unless a repeat is about to sound for it: one due within 60 seconds, that is not the last the ladder will make, once something from the escalation has been heard without a fault. Its Inspector row then reads _Joined an escalation that repeats (match 3), no alert of its own_. One that plays says both, as in _Played Glass — joined an escalation (match 3)_. A repeat that failed, sounded into a muted output or could not speak does not stand in for the next match, since silence needs proof that something is about to be heard.
- The Shortcut runs when tier 4 fires, and after that no more often than every 10 minutes while matches keep coming. A match that comes 10 minutes or more after the last run began runs it again with its own four fields. One that comes sooner is owed a page, which is sent when the 10 minutes are up, so the last incident of a burst is not left unpaged. The one notification owed a page is kept in memory until it is sent, or the escalation is acknowledged or missed while asleep, and then forgotten. A page that failed is tried again by the next match, and never while a run is still going. The Shortcut is given no count: it still holds the four fields of the match that caused the page.
- Acknowledging closes the burst, and the next match begins a new escalation and sounds. So does a match for another rule, one for a rule whose ladder you have since changed, and one that finds the escalation stopped repeating, acknowledged or missed while asleep. A match a snooze holds never joins one.
- The menu's **Acknowledge** does not end an alert that a match joined after the menu was built: it stays escalating, and the next menu lists it with its new count. The quit prompt asks again, naming the matches, when the total number of matches has grown since the question named it. It compares totals, so acknowledging another alert while the question is up can offset a match that joined one it named, and then **Quit** goes ahead without asking again.
- Built and tested, and seen in the app once, in part: on 2026-10-13, on macOS 27.2, the live check's burst of five banners was counted as one escalation. See [What it can't do (yet)](#what-it-cant-do-yet) and [A burst of matches](docs/getting-started.md#a-burst-of-matches) for what has not been seen.

**Launch at login, and which build is running**
- **Settings…** in the menu, after the rules and before **Quit SignalLadder**, opens a small window titled SignalLadder Settings. It has ⌘, in the menu and in the application menu of the main menu. Neither key has been pressed yet: the window has been opened from the menu item only.
- The window has one switch, **Launch at login**. It is off unless macOS already reports the login item as enabled, as it did, on macOS 26.7.1, for an entry added by hand in System Settings. SignalLadder never switches it on for you, and never switches it back on after you switch it off. Switching it on asks macOS to start SignalLadder when you log in, which macOS lists in System Settings › General › Login Items. Switching it off asks macOS to remove it.
- The sentence under the switch says only what macOS reports. It says SignalLadder is set to start when you log in only when macOS reports the login item as enabled. Otherwise it says macOS does not report it so. If you switched it on and macOS does not report it as enabled, one line in the menu above **Settings…** says so, and the icon does not change.
- A copy that cannot register gets a dimmed switch and the reason, with the way out: _Move SignalLadder to Applications, then open that copy._ That covers a copy run from `build/` and a copy macOS runs from a temporary location.
- At the foot of the window one line says which build is running, so a stale copy can be told from a new one, such as _Version 1.0.0 (1.0.0), built from a6de31b on 14 Oct 2026_, which is what the 1.0.0 download says. A build made from the source since then names the build number only when it differs from the version, so it leaves out the bracket when it would repeat it. One did on 2026-10-14, on macOS 27.2: _Version 1.0.0, built from 0b378c0 on 14 Oct 2026_. It adds _with local changes_ after the commit for a build made from an edited tree, and says the commit was not recorded for a build made outside a git checkout. It is built so that you can select it and copy it into a bug report, and copying it has not been tried. Nothing about it uses the network.
- Beneath that line, **Latest Release on GitHub…** opens [the latest release](https://github.com/JWhite212/SignalLadder/releases/latest) in your browser, so you can compare its version with the line. SignalLadder checks nothing: your browser makes the connection when you press it, and the address carries nothing about your Mac or the build. It is built and tested, and was seen in the app on 2026-10-14, on macOS 27.2: pressed through the Accessibility API, it opened the release's page in Chrome, and no connection by SignalLadder was seen. It has not been clicked with a mouse, or seen on macOS 14 or 15, in dark mode or with another browser.
- SignalLadder has no guard against a second copy running.
- Built and tested. How far it has been seen is under [What it can't do (yet)](#what-it-cant-do-yet).

**A guided first run**
- On a new install, SignalLadder opens a window titled SignalLadder Setup Guide by itself, and it does the same when you began the guide and did not end it. It explains each step before it asks for anything, and asks macOS for Accessibility or for notifications only when you press that step's button. The steps are how SignalLadder works, Accessibility, Notifications, proving it can read, a first rule, muting the source app, your Focus settings and keeping it running. On a Mac that already has Accessibility and has not begun the guide, or whose guide was finished or closed, no window opens and SignalLadder asks macOS for the two permissions at launch, as it always did.
- A rail beside the step lists all eight and where each stands, in words as well as a symbol. It cannot be clicked: there is no going back and no jumping. A step done on your word, such as muting, says so in its label.
- **Prove it can read** has SignalLadder show itself a test banner and read it back, which shows that it can read its own banner and says nothing about your other apps. It is a soft gate: if it fails, the step shows the cause and its advice and offers **Continue without verifying**.
- You make your first rule from a real notification. The step lists the apps whose banners SignalLadder has read, by name only, and opens the rule editor on the one you pick. Until something has arrived it shows a practice command as text to select. SignalLadder never runs it and never copies it.
- The last step's **Launch at login** box starts ticked, so pressing **Continue** switches it on, which asks macOS to list SignalLadder as a login item. **Skip**, or unticking the box first, switches nothing on. The box is shown only where registering can succeed.
- A summary ends the guide. It keeps what SignalLadder read apart from what is only your word, the muting and your Focus settings, and ends with **Finish**.
- Closing the window, or pressing **Not now**, ends the visit, and the guide does not open again by itself. While the guide is not finished and Accessibility, Notifications or a first rule is still to do, one line in the menu beneath the health line says so (_Setup is not finished — still to do: Accessibility and a first rule_), and choosing it opens the guide. So does **Open the Setup Guide…** in Settings, whose Setup group says where the guide stands. Quitting with the guide open is not closing it: it opens again at the next launch.
- It keeps how far you got as a short list of fixed words in SignalLadder's preferences, and nothing else: no name, no app and no notification text. The guide names apps in its two lists, repeats the name of the one you picked in the sentence beside its button and in what VoiceOver reads for its row, and never shows a title or a body.
- Built and tested, and seen in the app in part, on macOS 27.2. See [The Setup Guide](docs/getting-started.md#the-setup-guide) for what was seen and what has not been.

**Quiet on purpose**
- A `"silent"` rule claims matching notifications, so a catch-all such as _everything else from Teams_ stays quiet while the narrow rules above it still sound.
- A menu walkthrough takes you to each chatty app's notification settings so you can switch its own sound off.

**Honest about its own health**
- A real round-trip self-test, not a guess. The menu reads _Working — verified 3 min ago_, _Cannot verify itself_, _Could not read some banners_ or _NOT capturing notifications_.
- Stale evidence is never presented as current.
- If capture stops, you get a changed menu-bar icon, a beep and, when banners can be shown, a notification. That is three channels, so no single fault can silence all of them. While you are on call the beep repeats for as long as the fault stands.
- SignalLadder keeps reading while the status menu is open and while its own quit prompt is up. That was checked with a stand-in for capture's source in test programs, and then seen in the app itself on 2026-10-02, on macOS 26.7.1, with the status menu held open and with the quit prompt up. It is not yet known that a banner captured then is played and spoken.

**Loud about broken rules, never silent**
- A misspelt sound, a missing voice or an unknown key is reported when the rules load, by rule name, not discovered at 3 a.m.
- One broken rule never switches the others off.
- A Shortcut name the Shortcuts app does not list is a warning and not a refusal. The rule stays in effect, and the menu, the icon and the editor say the name was not found.

**Careful with your data and your rules file**
- SignalLadder's own code makes no network connections, and the app has no third-party dependencies.
- Notification text stays in memory and is gone when you quit. There are two exceptions: text you choose to put in a rule, and the four fields of a notification that a Shortcut receives when you make one an escalation's last step. That file is deleted as soon as the Shortcut ends. **Test Shortcut** writes the same file with a made-up test notification and none of yours. [Details](docs/privacy.md).
- Rules live in a readable JSON file. Saves are atomic and keep the previous version, and SignalLadder never silently overwrites a file you changed by hand: it asks first, and if you save anyway it keeps your edited file as a dated copy.

**Small and native**
- Swift and SwiftUI, about 6 MB from a 3.4 MB download, and event-driven. Nothing polls except the self-test: every 30 minutes, or every 5 while you are on call, plus a few one-off checks after a launch, after a wake while on call, after a failure or while one is blocked. An escalation adds timers of its own only while it is live, a long one that a match has joined adds one more only while a page is owed, and a snooze adds one, set for its end, only while it runs.

## Screenshots

<table>
  <tr>
    <td width="58%" valign="top">
      <a href="docs/assets/screenshots/inspector.png"><picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screenshots/inspector-dark.png">
        <img src="docs/assets/screenshots/inspector.png" alt="The Inspector listing recent notifications, each with the rule it matched and what was done">
      </picture></a>
    </td>
    <td width="42%" valign="top">
      <a href="docs/assets/screenshots/menu.png"><picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screenshots/menu-dark.png">
        <img src="docs/assets/screenshots/menu.png" alt="The menu a right-click on the icon opens, with on-call mode on, showing health, the ticked On Call item with the lines the menu adds under it, the capture count, rule status, the last match, Settings… and Quit">
      </picture></a>
    </td>
  </tr>
  <tr>
    <td><strong>The Inspector.</strong> The last 50 notifications, what each field holds, which rule matched and what played.</td>
    <td><strong>The menu.</strong> What a right-click on the icon opens. Health first, unless an alert is waiting, then, only while setup is not finished, one line that opens the Setup Guide, then <strong>On Call</strong>, then <strong>Snooze</strong>, then the rules in effect and the last thing that sounded. The picture shows on-call mode on, since 09:00, with the self-test running and the Mac kept awake, so under <strong>On Call</strong> are the lines the menu adds while you are on call. Off call, <strong>On Call</strong> is unticked and has none of those lines under it. The picture is drawn from SignalLadder's own menu text with made-up values; it was not captured from a running copy, and it was drawn before the <strong>Snooze</strong> item was built, so it does not show it, and it shows no setup line either. In the app, <strong>Snooze</strong> is the item after the last of the On Call lines, and its own lines (when it ends, what it quiets, what it held and <strong>Dismiss</strong>) come beside it while there is something to say.</td>
  </tr>
  <tr>
    <td width="58%" valign="top">
      <a href="docs/assets/screenshots/panel.png"><picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screenshots/panel-dark.png">
        <img src="docs/assets/screenshots/panel.png" alt="The escalation panel with two rows, a red one for tier 3 with its matches and repeats and an orange one for tier 2, each with the rule's name, when it began and an Acknowledge button">
      </picture></a>
    </td>
    <td width="42%" valign="top">
      <a href="docs/assets/screenshots/popover.png"><picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screenshots/popover-dark.png">
        <img src="docs/assets/screenshots/popover.png" alt="The popover with three escalating alerts in red, orange and amber, a line counting one more, Acknowledge All (4), then capture health, on-call mode, the rules in effect, the Inspector, Rules and Snooze tiles and the commands">
      </picture></a>
    </td>
  </tr>
  <tr>
    <td><strong>The panel.</strong> One block for each alert still escalating, in its tier's colour, over every app until you acknowledge it.</td>
    <td><strong>The popover.</strong> What a click on the icon opens: what is waiting and <strong>Acknowledge</strong> first, then the menu's own lines under headings, three tiles and the commands. Both pictures are drawn by SignalLadder's own code with made-up values and were not captured from a running copy. The popover is on glass, as on macOS 26 and later, and the panel on the solid ground, as on macOS 14 and 15.</td>
  </tr>
  <tr>
    <td colspan="2">
      <a href="docs/assets/screenshots/rule-editor.png"><picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screenshots/rule-editor-dark.png">
        <img src="docs/assets/screenshots/rule-editor.png" alt="The rule editor with the first of four numbered rules selected, each row with a strip of its ladder, showing the rule's conditions, the two notifications it matches, an On call ladder as four tier capsules, and under Tier 1 a Glass sound at +6 dB followed by speech">
      </picture></a>
    </td>
  </tr>
  <tr>
    <td colspan="2"><strong>The rule editor.</strong> Conditions, a live dry-run against real traffic, and the ladder with each tier's settings, before anything is saved.</td>
  </tr>
</table>

<sub>Screenshots show made-up notifications.</sub>

## Getting started

**To download it**, get `SignalLadder-1.3.0.dmg` from [the latest release](https://github.com/JWhite212/SignalLadder/releases/latest), open it, drag SignalLadder to Applications and open it from there. It is signed with a Developer ID and notarised by Apple. Then go on to the Setup Guide below. SignalLadder never checks for a new version, since it makes no network connection: [Updating](docs/getting-started.md#updating) says how to hear of one and how to replace your copy.

**With Homebrew**, run `brew install --cask jwhite212/signalladder/signalladder`. It installs the same signed, notarised disk image from the latest release, and `brew upgrade --cask signalladder` replaces it with a later one once that is in [the tap](https://github.com/JWhite212/homebrew-signalladder). SignalLadder itself still never checks for one.

**To build it yourself**, you need an Apple silicon Mac running macOS 14 Sonoma or later, a Swift 6 toolchain (from Xcode or its command-line tools), and a code-signing identity. SignalLadder does not support Intel Macs. It is developed and tested on macOS 26. The Setup Guide was seen on macOS 27.2 on 2026-10-12, and the live check was run there on 2026-10-13. macOS 14 and 15 are supported targets but have not yet been checked on a real Mac.

```bash
git clone https://github.com/JWhite212/SignalLadder.git
cd SignalLadder
security find-identity -v -p codesigning        # copy the 40-character SHA-1 of an identity
SIGNALLADDER_IDENTITY=<that SHA-1> ./Scripts/make-app.sh release
open build/SignalLadder.app
```

A real signing identity is required because macOS ties the Accessibility permission to the app's signature. An ad-hoc signature changes on every build, so macOS would forget the permission each time. An Apple Development certificate, which Xcode creates for any Apple ID, should do, though only Developer ID signing has been tried. [Getting started](docs/getting-started.md) has the details.

Then, on a new install, [the Setup Guide](docs/getting-started.md#the-setup-guide) opens by itself and goes through these steps, and two more (how SignalLadder works, and proving that it can read), explaining each before it asks for anything. It has been seen in the app in part, so the steps are written out here to be done by hand:

1. **Grant Accessibility** when asked, in System Settings › Privacy & Security › Accessibility, and **allow notifications**. SignalLadder needs its own banners to test itself. The Setup Guide asks for each only when you press its button.
2. **Open the Inspector.** Click the icon in the menu bar and press **Inspector** (⌘I), then let a few notifications arrive.
3. **Make a rule** with **Make a Rule from This…**. Watch the dry-run, pick a sound, switch the rule **On** and **Save**.
4. **Mute the source app.** Right-click the icon to open the menu, whose walkthrough opens the app's notification settings. Turn its sound off there so SignalLadder is its only voice.
5. **Check Focus.** Banners are not drawn during Do Not Disturb or a Focus, so nothing can be read while one is on.
6. **If you are on call, start it at login.** Choose **Settings…** in the menu and switch on **Launch at login**. It is not offered from `build/`, so move the app to Applications and open that copy. Without it, a restart or a log out leaves nothing watching until you start SignalLadder yourself.

The full walkthrough is in **[docs/getting-started.md](docs/getting-started.md)**.

## Rules in a file

Most people build rules in the editor. Underneath, they are plain JSON that you can read, diff and edit by hand:

```json
{
  "version": 3,
  "rules": [
    {
      "id": "22DADAB1-69F4-43C2-A40B-F827609BB8B1",
      "name": "Production incidents",
      "condition": {
        "and": [
          { "field": "app", "op": "equals", "value": "Microsoft Teams" },
          { "or": [
              { "field": "title", "op": "matches", "value": "#prod-*" },
              { "field": "title", "op": "matches", "value": "#incident-*" }
          ] }
        ]
      },
      "alert": {
        "sound": "Glass",
        "gainDB": 6,
        "speak": { "voice": "com.apple.voice.compact.en-GB.Daniel", "template": "{app}: {title}" }
      }
    },
    {
      "id": "80F68FFD-38CE-4845-9C7C-88B33ED4418E",
      "name": "Everything else from Teams",
      "condition": { "field": "app", "op": "equals", "value": "Microsoft Teams" },
      "alert": "silent"
    }
  ]
}
```

Give each rule an `id` of its own, any UUID, such as one `uuidgen` prints in Terminal. The editor writes one for you when it saves. A rule without one gets a new id each time the file loads, so a burst that is escalating when you reload begins a second escalation, with a second panel row and a second page.

Every key, operator, alert and error message is explained in **[docs/rules-format.md](docs/rules-format.md)**.

## Privacy

- SignalLadder reads banners from Notification Centre and nothing else, and it only reads.
- Its own code has no networking, telemetry, analytics or update checks, and the app has no third-party dependencies.
- The one other program it runs is Apple's `/usr/bin/shortcuts`, and only for a rule that names a Shortcut: to check that the name exists when the rules load and while the app runs, to run it as an escalation's last step, and to run it when you press **Test Shortcut** in the rule editor.
- It keeps the last 50 notifications in memory, never writes their text to its logs, and forgets them when you quit. A notification that is still escalating stays in memory until it is acknowledged and finished with, even after it drops out of those 50. A long escalation that matches have joined may also hold the newest one it owes a page, until that page is sent or the escalation is acknowledged or missed while asleep.
- Notification text reaches disk in two places only. One is text you put into a rule condition yourself, which is saved in your rules file. The other is the temporary file a Shortcut reads when an escalation's last step runs one. It holds four fields of the notification (app name, title, subtitle and body) and is deleted as soon as the Shortcut ends. **Test Shortcut** writes the same file, but holds a made-up test notification. What the Shortcut then does with that text is up to the Shortcut you wrote.
- Its preferences hold six small things and no notification text: one-way hashes of the names of apps you marked as muted, the time you switched on-call mode on, whether you switched Launch at login on, which is true or false, the time a snooze ends, how many matches snoozes held for each rule you ticked, as whole numbers keyed by the rule's id, and how far the Setup Guide got, as a short list of fixed words such as `started` and `finished`. The counts hold no rule name, no app name and no notification text: a rule's name is looked up from your rules when the menu shows it. The fixed words hold no name and no text either.
- It does not start itself unless you switch on Launch at login in Settings. Then it asks macOS to list it as a login item, which you can see and remove in System Settings. SignalLadder imports Apple's ServiceManagement framework for that, in one file. It asks macOS to register or unregister it only when you press the switch or a button. It also reads the login item's status, which changes nothing, when it starts, at each health check, when the menu opens, when Settings is shown and when you come back to SignalLadder, among other times.
- It needs two permissions: Accessibility, to read banners, and Notifications, to test itself. It does not use the microphone, camera, screen recording or full disk access. The global acknowledge shortcut needed no permission prompt on macOS 26.7. Other versions have not been checked.

The full account, including what is stored where and how to remove it all, is in **[docs/privacy.md](docs/privacy.md)**.

## What it can't do (yet)

SignalLadder is honest about its limits, because an on-call tool that overstates itself is worse than none.

- **It runs on Apple silicon Macs only.** SignalLadder is built for arm64. There is no Intel or universal build, and an Intel Mac is not supported.
- **It can only read banners that macOS draws.** During Do Not Disturb or a Focus, or for an app whose banners are switched off, there is nothing to read, and so nothing to escalate either. Check whether a Focus turns on when your screen locks.
- **A rule that asks for a locked screen may never match.** On the one Mac it was measured on, macOS 27.3 on 2026-11-26, nothing was captured while the screen was locked: one notification posted before the lock was read at once, and five posted during it were not read at all. Whether a Focus was on was not read. The rule editor says so beside the condition. Do not hang an alert you depend on from it until the Inspector has shown you a match marked _screen locked_.
- **Notifications that arrive within a few milliseconds of each other can be lost without a word.** macOS draws only the last of them, and nothing on screen shows that the others came, so SignalLadder can neither read them nor say they were missed. Measured on macOS 27.2: 12 test notifications posted with no delay, about 5 ms apart, left only the last on screen. At 50 ms apart all 12 were read, and at 20 ms, 11 of 12. The lost ones are still in Notification Centre's list. Whether real apps ever send notifications that close together is not known.
- **Health can be up to about 30 minutes old, or about 5 while you are on call.** If capture stops between self-tests, the menu still shows the last success until the next test runs. That is why it always says how long ago the last one was.
- **Notification Centre's list has only been checked on macOS 26.7.** There, opening it does not sound old notifications again. But a notification that arrives at the very moment you open it is taken for an old one, and may not sound. On other versions, including macOS 14 and 15, the list may be built differently, and old notifications could sound again when you open it.
- **It can't check that you muted the source app.** macOS doesn't let other apps read notification settings, so the walkthrough records your word and says so.
- **The ladder editor has not been opened in the app as it is now drawn, and its live checks are not done.** The editor before it was opened in SignalLadder itself and showed what it should. The four capsules, with each tier's settings beneath, have been seen in a window drawn by the editor's own code, and what its controls decide and say is tested. The live checks that use each control, run a real Shortcut from it and follow a ladder it wrote to the end are still to do. Until then, read what the editor writes in `rules.json`. See [In the rule editor](docs/rules-format.md#in-the-rule-editor).
- **A long sleep ends an escalation.** If the Mac sleeps for more than five minutes while an alert is escalating, SignalLadder marks it _missed while asleep_ when the Mac wakes, instead of sounding alarms that are hours old. A Shortcut it had not yet run, such as the one that pages your phone, still runs once, at once, on waking, even if its delay had not run out, so the page arrives late rather than never. It stays on the menu, and on the panel if the panel had appeared, until you acknowledge it. After a shorter sleep the ladder resumes. SignalLadder works out how long the Mac slept from the clock and the Mac's awake time. Apple documents that awake time stops during sleep, but this has not yet been measured on a Mac that sleeps.
- **On-call mode checks only what it can read, and it has been seen in the app only in part.** It cannot read whether a Focus is on, or whether you muted the source app, and a Mac that sleeps with its lid closed or is put to sleep by hand captures nothing and SignalLadder cannot wake it. It does not start itself after a restart or a log out unless you have switched on Launch at login, so a restart leaves nothing watching until you start it. While you are on call it says when macOS does not report Launch at login as enabled. Its decisions are tested. On 2026-10-02, on macOS 26.7.1, capture kept running with the status menu held open and with the quit prompt up, the quit prompt was asked on a menu Quit, and the hold against idle sleep was taken at switch-on and released at switch-off. At 23:01 that day a real restart while on call, with no prompt showing, quit without one, and SignalLadder came back on call when it was started again. On 2026-10-05 a real log out with the quit prompt already showing was answered by the system's power-off notice and ended cleanly, and macOS then started SignalLadder at login, back on call, with capture attached 0.8 s after launch and no beep heard. On 2026-10-13, on macOS 27.2, the live check (`Scripts/verify-live.sh`, a developer tool: see [Checking a running build](CONTRIBUTING.md#checking-a-running-build)) ran with `--on-call`. It switched the mode on, saw the menu show the since-line and the saved `onCallSince` written, switched the mode off and saw the key gone, with `rules.json` unchanged. Not seen: the check window and the icon states on a real screen, the repeating health beep and any beep at the Alert volume, the Mac kept awake on a Mac that can idle-sleep, a shut down, with the quit prompt showing or without it, a restart with the quit prompt showing, a log out with no prompt showing, and the hold surviving an escalation ending. The status menu holding still has not been seen either, and nothing of on-call mode has been seen on macOS 14 or 15. See [On-call mode](docs/getting-started.md#on-call-mode).
- **Snooze is built and tested, and it has been seen in the app only in part.** On 2026-10-05, on macOS 26.7.1, on a build of the snooze branch, with no rule ticked, the menu showed **Snooze** under **On Call** with its four lengths and _Snooze quiets no rules yet_; a 15-minute snooze started from the menu saved an end exactly 15 minutes later; the icon's description and tooltip read _SignalLadder — snoozed until 22:41, no matches held_; the menu read _Snoozed until 22:41 — quiets 0 of 10 rules_ and _Still alerting_, with three names and _and N more_; the submenu gained **End Snooze**, which took the saved end away and put the icon back to normal; and the rule editor showed **Stay quiet while I have snoozed**, unticked and usable. On 2026-10-13, on macOS 27.2, the live check ran with `--snooze`. It put its marker rule, which has the box ticked, first in `rules.json`, started a 15-minute snooze, saw the menu show the marker's one match held and shown as held while snoozed, ended the snooze, dismissed the marker's summary and put `rules.json` back byte for byte. The owner had no rule ticked for snooze, so none of theirs was quieted. Not seen: a match held for a rule ticked in the editor; the Inspector row of a held match, and whether ending the snooze made a sound, neither of which was recorded in that run; **Dismiss** pressed with a match held while the menu was open; the beep when a snooze that held something runs out; a snooze ending across a sleep; a relaunch in the middle of a snooze; on-call mode switched on during a snooze; the moon and the tray at menu-bar size; and any of it on macOS 14 or 15. What it does is decided in code that is tested with an injected clock, so read what was not seen as what it is built to do. It holds only what you ticked, only a rule that makes a sound, and never a rule whose last step is a Shortcut, and it does not touch an alert already escalating, so a page already climbing keeps climbing until you acknowledge it. The end of a snooze is compared with the clock each time it is read and not only when a timer fires, and it is never longer than 2 hours from now, but that a timer fires, and that the Mac then beeps on waking, has not been seen. What the preferences give back for its two saved values was tested only as a property list round trip: the saved end was seen written and taken away, and neither value was seen read back. Its live checks are still to do, among them a banner posted while the menu is held open, **Dismiss** pressed with a match held in that time, a snooze ending across a real sleep, the beep at the Alert volume and the moon and the tray at menu-bar size. See [Snooze for a meeting](docs/getting-started.md#snooze-for-a-meeting).
- **One escalation for a burst is built and tested, and it has been seen in the app once, in part.** On 2026-10-13, on macOS 27.2, the live check ran with `--escalation`. It put its marker rule first in `rules.json`, a rule whose ladder repeats, and posted five banners under the marker's title. The menu said _1 alert escalating_ and showed **Acknowledge**, its count was 5 matches against the 5 banners the log said were presented, and the run then acknowledged it and put `rules.json` back byte for byte. That is the first time one escalation for a burst was seen in the app. Not seen, or not recorded in that run: a real burst on anyone's own rules, whether one that repeats or one that does not; a panel row or an Inspector row with a count; a menu held open while a banner joined, and a banner joining while the quit prompt was up; a Shortcut run a second time, since the marker's ladder has no Shortcut; a joined match's alert and its spoken line heard; a Mac that slept; and any of it on macOS 14, 15 or 26. What it does is decided in code that is tested with an injected clock, so read what was not seen as what it is built to do. It counts matches, and it cannot tell one incident from two: a match that joins while a repeat is about to sound plays nothing of its own, so two different incidents in one burst can sound like one, and the panel names the rule and counts matches and nothing more. A banner that capture reads twice counts twice. The phone page for an incident inside the 10 minutes after one waits for the 10 minutes, unless the earlier one failed, and the Shortcut is not told how many matches there were. Its live checks are still to do, among them a real burst on a rule that repeats and on one that does not, a banner posted while the menu is held open and while the quit prompt is up, and a joined match's alert and its spoken line heard. See [A burst of matches](docs/getting-started.md#a-burst-of-matches).
- **Launch at login has been registered and started at login on macOS 26.7.1 only.** On 2026-10-05 a Developer ID build run from `build/` opened Settings from the menu's **Settings…**. The switch was dimmed and off, the window said Launch at login is not offered from where that copy is running and that SignalLadder should be moved to Applications, and the version line named the commit and the date. The menu had **Settings…** before **Quit SignalLadder** and no Launch at login line, since Launch at login had never been switched on. From a copy in `/Applications` the owner then switched it on, at 15:49:40, and macOS registered it, its background-task record reading app, enabled, allowed and notified, with capture staying healthy. After a log out that evening, at 17:45:27, macOS started SignalLadder as a login item, one copy, and it came back on call. Replacing the bundle in place, as an update does, kept it registered, which was seen twice that evening. Not seen: the errors 3, 6, 11 and 12, a status of needing approval, a translocated copy, which macOS runs from a temporary location, a copy in `~/Applications` registering, SignalLadder's own switch turned off, the window in dark mode, pressing ⌘, in either menu, selecting and copying the version line, the on-call finding and its button on screen, and any of it on macOS 14 or 15. What macOS reports for a login item was read on macOS 26.7.1 with a stand-in app, signed as SignalLadder is and not SignalLadder itself: a copy never registered read as not found, in Applications and outside it; an entry added by hand in System Settings read as enabled; and registering twice made one entry. So Settings, which shows what macOS reports, shows an entry you added by hand as on, and switching it off removes it. Whether macOS 14 and 15 report a hand-made entry as enabled is not known. On macOS 27.2, on 2026-10-12, on a Mac that already had it on, Settings was seen with Launch at login on and the Setup Guide's summary said it is set. On 2026-10-14 it stayed registered there when the released 1.0.0 in `/Applications` was replaced in place by a build of `main` copied over it. That is not an update from one release to the next made from a DMG, which has not been seen. Registering it and a login were not seen there. See [Keep it running](docs/getting-started.md#keep-it-running).
- **The Setup Guide is built and tested, and it has been seen in the app only in part.** On 2026-10-12, on macOS 27.2, a Developer ID build replaced the owner's copy in `/Applications` in place, on a Mac that already had Accessibility, notifications, 10 active rules and Launch at login, with nothing saved for the guide. No window had opened 10 seconds later and no permission prompt appeared, and the menu, read shortly after, said _Working — verified just now_ with no setup line. The owner then opened Settings, which showed its Setup group and **Open the Setup Guide…**, opened the guide from it and clicked through it to **Finish**. `setupProgress` then held `started`, `introductionSeen`, `focusAttested` and `finished`, and Settings read _You finished the Setup Guide._ Pressing **Open the Setup Guide…** again opened the window, titled SignalLadder Setup Guide, with the rail of eight steps and the summary, and closing it with its close button changed nothing saved. What each screen said on the way through was not recorded. Not seen: a fresh install and the guide opening at launch, the launch prompts being skipped, the menu's setup line, **Check again**, the sentences that stand where an alert used to, the steps that ask for a permission, make a first rule, mute an app or show the Launch at login box, the rail's states and VoiceOver, dark mode, macOS 14 and 15, and anything on macOS 26 (the earlier features were seen on macOS 26.7.1, and this was 27.2). What it does is decided in code that is tested, so read what was not seen as what it is built to do. See [The Setup Guide](docs/getting-started.md#the-setup-guide).
- **The live check has passed against a signed build, and it has not been interrupted.** On 2026-10-13, on macOS 27.2, with the owner's approval, `Scripts/verify-live.sh` ran against a Developer ID build of `main` at `d41dfbd` (1.0.0) in `/Applications`. It passed by default 15 of 15, with `--on-call` 25 of 25, with `--snooze` 29 of 29 and with `--escalation` 27 of 27. What each flag saw is under on-call mode, snooze and the burst above. A default run of the script as it stands at `877ebc3` passed 16 of 16, with its check that the test banner was drawn passing. Not seen: a run interrupted with ^C, the run after a killed one, and anything on macOS 14, 15 or 26 for the features built since 2026-10-06, which are one escalation for a burst and the Setup Guide. The script is a developer tool: see [Checking a running build](CONTRIBUTING.md#checking-a-running-build).
- **The acknowledge shortcut is fixed.** ⌃⌥⌘A acknowledges everything listed, and does nothing when nothing is. There is no setting to change it. If SignalLadder cannot register it, it logs that and the On-Call Check says so, with a short line in the menu while you are on call, and the menu and the panel's buttons still work.
- **It cannot see what a Shortcut does.** A Shortcut counts as started if it is still running a second after it launches, or if it exits successfully, and as failed otherwise. One that starts and then stops with an error is reported as failed when it stops. SignalLadder never waits for one and never shows or logs what it prints. Whether it then reaches your phone is up to the Shortcut.

More symptoms and fixes are in **[docs/troubleshooting.md](docs/troubleshooting.md)**.

## Roadmap

**Working today**
- [x] Capture of notification banners through Accessibility, with a self-testing health monitor and three alarm channels
- [x] The Inspector: the last 50 notifications, what matched and what played
- [x] Rules with nested conditions, glob patterns, first-match-wins order and silent rules
- [x] The rule editor, with a live dry-run, **Make a Rule from This…** and safe saving
- [x] Level-matched sounds, custom sounds and spoken alerts
- [x] The mute walkthrough and output-muted warnings
- [x] Alerts that keep going until acknowledged: a panel over every app, a repeating alert with caps and a Shortcut as a last resort, set up in the rule editor or written in `rules.json` ([Escalation](docs/rules-format.md#escalation))
- [x] Acknowledging from the panel, the menu or a global shortcut

**1.0** (released as v1.0.0)

A tick means it shipped in 1.0.0. Beside each item is what has been seen of it in the app, and the live checks still to do.

- [x] Setting up an escalation in the rule editor, from a preset or step by step, instead of writing it in `rules.json` by hand. Built and tested, and seen in the app; its live checks are still to do
- [x] An on-call switch, with a faster self-test while you are on call, a health beep that keeps going, a check window and a hold against idle sleep. Built and tested, and seen in the app in part: on macOS 26.7.1, capture running with a menu held open and with the quit prompt up, the quit prompt, a real restart and a real log out while on call, and the hold taken and released; and on macOS 27.2, the live check switching it on and off. Its live checks are still to do. They include the check window on a real screen, the beeps at the Alert volume, the Mac kept awake on a Mac that can idle-sleep, the hold surviving an escalation ending, a shut down, a restart with the quit prompt showing, and a log out with no prompt showing
- [x] Snooze for a meeting, which cannot quietly swallow a real page. Built and tested, and seen in the app in part: on macOS 26.7.1, with no rule ticked, its menu, its icon's description and tooltip, **End Snooze** and the editor's switch; and on macOS 27.2, the live check's own rule, which has the box ticked, holding a match. Its live checks are still to do. They include a rule you ticked in the editor being held, a banner posted while the menu is held open, **Dismiss** with a match held in that time, a snooze ending across a real sleep, a relaunch in the middle of a snooze, on-call mode switched on during a snooze, the beep at the Alert volume, and the moon and the tray at menu-bar size
- [x] One escalation for a burst of matches, instead of one per match. Built and tested, and seen once in the app, in part: on macOS 27.2, the live check's burst of five banners was counted as one escalation. Its live checks are still to do. They include a real burst on a rule that repeats and on one that does not, a banner posted while the menu is held open and while the quit prompt is up, a Shortcut run a second time, and a joined match's alert and spoken line heard
- [x] Launch at login, in a small Settings window, with a line that says which build is running. Built and tested, and seen in the app on macOS 26.7.1: the window, registering from Applications, macOS starting it at login and an update keeping it registered; and on macOS 27.2, Settings showing it on for a Mac that already had it on, and that copy staying registered when it was replaced in place. Its live checks on macOS 14 and 15 and for the error cases are still to do
- [x] A guided first-run setup, the Setup Guide. Built and tested, and seen in the app in part, on macOS 27.2: Settings' Setup group, and the guide opened from it, clicked through to **Finish** and opened again to show its rail and summary, on a Mac that was already set up. No fresh install was seen, and the guide was not seen to open by itself at launch. Its live checks are still to do. They include a fresh install met by the guide with no system prompt before its explanation, the menu's setup line, **Check again**, the steps that ask for a permission, make a first rule, mute an app and show the Launch at login box, VoiceOver, dark mode, and macOS 14, 15 and 26

**Release**
- [x] A free, signed and notarised download, with building from source still free
- [ ] Later, a paid Pro edition with extra features. Everything SignalLadder needs to make sure you don't miss a page stays in the free app.

**1.3** (released as v1.3.0)

A tick means it shipped in 1.3.0. Beside each item is what has been seen of it in the app.

- [x] **Add Sound…** in the rule editor, so a sound of your own no longer needs the folder made and the file placed by hand. Seen in the app only as far as the buttons being there: adding a file by the chooser and by a drop are still to be tried
- [x] Conditions on time of day, screen lock and how often an app is sending. Seen in the app only as far as the menu and its three items being there: none has been seen to match a real notification, and a locked screen matched nothing on the one Mac it was measured on
- [x] The Night watch design: a navy popover on a click of the icon with the menu on a right-click, the escalation panel and the ladder in tier colours, and a fault drawn with a line and not in orange. Seen in the app in part: the popover was opened there on macOS 27.3, and the capsule and the panel have been seen only in windows drawn by their own code

**1.4** (built on `main`, not released)

A tick will mean it shipped in 1.4. Beside each item is what has been seen of it in the app.

- [ ] A sound editor, opened with **Edit Sound…** in the rule editor: trim, cut, repeat and fade a sound, hear it as the rule would play it, and be warned when it would make a poor alert. Built and tested. Its window has been read in the app through the Accessibility API; a save has not been tried there, and it has not been seen
- [ ] **Make a Sound…**, which makes a sound from nothing as a pattern of pulses, with a more urgent pattern to start from for each later tier. Built and tested. On macOS 27.3, **Play** and **Make** were pressed through the Accessibility API from the first alert, the repeat and a last alert, and each made its sound and set only its own step's. No made sound has been heard, and the sheet has not been seen
- [ ] Joining sounds: in the same sheet, a list of parts, each a sound of yours, a macOS sound, the pattern or a silence, made end to end into one new sound. Built and tested, and worked through the Accessibility API in the app. Not yet seen or heard
- [ ] A spoken word: a part that is a word or short phrase, said once by a voice of the Mac's and kept as sound, so the made sound needs no voice afterwards. Built and tested. Not yet run in the app

The [changelog](CHANGELOG.md) records what changed in each release. Design notes and milestone plans live in [`docs/dev/`](docs/dev/).

## FAQ

<details>
<summary><strong>Why isn't it on the Mac App Store?</strong></summary>

Apps on the Mac App Store must run in Apple's sandbox, and the sandbox blocks the Accessibility API that SignalLadder uses to read banners. Instead, signed, notarised builds come directly from this project, on [the Releases page](https://github.com/JWhite212/SignalLadder/releases/latest).
</details>

<details>
<summary><strong>Does it send my notifications anywhere?</strong></summary>

No. SignalLadder's own code contains no networking at all, and it has no third-party dependencies that could add any. You can check this in the source. The one way a notification's text can leave your Mac is a Shortcut you name as an escalation's last step: it is handed four fields of the notification, and what it does with them, including sending them anywhere, is up to the Shortcut you wrote. A spoken alert goes to macOS's own speech synthesis. [docs/privacy.md](docs/privacy.md) covers what it keeps and where.
</details>

<details>
<summary><strong>How do I hear about a new version?</strong></summary>

SignalLadder never checks, because it makes no network connection. Watch the repository's releases on GitHub (**Watch › Custom › Releases**), or follow the releases feed, `https://github.com/JWhite212/SignalLadder/releases.atom`, in a feed reader. To look for yourself, **Latest Release on GitHub…** in Settings, beneath the version line, opens the latest release in your browser. [Updating](docs/getting-started.md#updating) has the steps to replace your copy.
</details>

<details>
<summary><strong>Why does it need Accessibility access?</strong></summary>

It is the only way for one app to read another app's notification banners on macOS. The permission itself is broad. SignalLadder uses it only to read Notification Centre's banners, and the code that does so is in [`Sources/NotificationCapture`](Sources/NotificationCapture) for anyone who wants to audit it.
</details>

<details>
<summary><strong>Why do I see a "SignalLadder self-test" banner?</strong></summary>

That is how SignalLadder proves it can still read notifications. It posts a silent banner to itself, checks that it captured it, and removes it. This happens at launch, again two minutes later, and then every 30 minutes (every 5 while you are on call), with retries sooner if one fails. If you switch SignalLadder's own banners off, it can no longer verify itself and says so.
</details>

<details>
<summary><strong>Which apps does it work with?</strong></summary>

Any app whose notifications appear as banners. It was built for Microsoft Teams, where busy channels bury the messages that matter, but rules can match any app. Open the Inspector to see exactly what an app sends before you write a rule for it.
</details>

<details>
<summary><strong>Will it read my messages aloud?</strong></summary>

Only if you give a rule a spoken alert. The default line is the app and the title, such as _"Microsoft Teams: #prod-payments"_. The message body is left out unless you add `{body}`, and a spoken line is capped at 240 characters. The menu never shows notification text.
</details>

<details>
<summary><strong>Is it free?</strong></summary>

Yes. The source code is free software under the GNU General Public License v3.0, and the plan is to keep it that way. You can build it, read and change the code, and share it under the same licence.

The signed, notarised download on [the Releases page](https://github.com/JWhite212/SignalLadder/releases/latest) is free too, and everything SignalLadder needs to make sure you don't miss a page stays in it. A paid Pro edition with extra features may follow later, to fund the work. There is no paid edition yet.
</details>

## Contributing

Bug reports, ideas and pull requests are welcome. Please read **[CONTRIBUTING.md](CONTRIBUTING.md)** first. It covers setting up, the conventions the code follows and the one question every change is judged by. [docs/architecture.md](docs/architecture.md) explains how the pieces fit together. Pull requests also need the [contributor licence agreement](CLA.md): CLA Assistant asks on your first one.

When you report a bug, replace any names, channels and message text with placeholders. Notifications carry other people's words.

Have a question rather than a bug? **[SUPPORT.md](SUPPORT.md)** says where to look first.

Found a security problem? Please report it privately, as described in **[SECURITY.md](SECURITY.md)**.

Everyone taking part is expected to follow the **[Code of Conduct](CODE_OF_CONDUCT.md)**.

## Licence

SignalLadder is free software, released under the **[GNU General Public License v3.0](LICENSE)**. You may use, study, change and share it. If you distribute it, changed or not, you must do so under the same licence and make its source available.

Contributions are accepted under a [contributor licence agreement](CLA.md), which lets the maintainer offer SignalLadder on other terms as well as the GPL. [CONTRIBUTING.md](CONTRIBUTING.md#licensing-of-your-contribution) explains why.

Copyright © 2026 Jamie White.
