# Writing rules by hand

Most rules are easiest to make in the rule editor: the **Rules** tile in the popover (⌘E; the right-click menu has **Edit Rules…**), or **Make a Rule from This…** on a notification in the Inspector. This guide is for the file underneath, which you can also edit yourself. A rule marks the notifications it matches in the Inspector and, if you give it an alert, plays a sound or speaks a line when one arrives. A rule with no alert stays quiet, so you can prove it against real traffic before you trust it to wake you.

## Where the file is

```
~/Library/Application Support/com.jamiewhite.signalladder/rules.json
```

To edit it by hand, use **Open Rules File in Text Editor…** in the menu. If the file does not exist it is created with one example rule, switched off. After saving, choose **Reload Rules** (⌘R).

Apart from creating it when it is missing, SignalLadder writes this file only when you press **Save** in the rule editor: never on its own, never to tidy it, never to replace one that is damaged. When it saves:

- The version it replaces is kept beside it as `rules.previous.json`.
- The file is written in one step, so it is never missing or half-written, even if the Mac loses power mid-save.
- If the file changed since the editor opened it (you edited it by hand, say), the save stops and tells you what changed. You can reload what is on disk, or save anyway; saving anyway keeps the version it replaces as a dated `rules.replaced-….json`.
- It is rewritten in a standard layout (keys sorted, indented), and each rule gains an `"id"`. Your own formatting survives only in `rules.previous.json`.
- It is written at the oldest version that can hold your rules: `6` if a rule has a condition on the time, the screen lock or how often an app is sending, `5` if a rule has `quietWhenSnoozed`, `4` if a rule escalates, `3` if a rule speaks, `2` if a rule has any other alert, and `1` otherwise. A file that does not use the newest keys keeps the version it needs, and is not moved up to 6.

If the file cannot be read, is from a newer version of SignalLadder, or holds an entry that is not a valid rule, the editor shows why and does not let you save over it: fix it here first.

The same holds for a key at the top of the file besides `version` and `rules`, a `"_comment"` for example. SignalLadder loads the file and runs its rules as they are, but the editor writes back only `version` and `rules`, so it would drop the key. It opens the file read-only, names the key, and leaves it to you to edit the file by hand.

## The shape

```json
{
  "version": 2,
  "rules": [
    {
      "name": "Weather stays quiet",
      "condition": { "field": "app", "op": "equals", "value": "Weather" },
      "alert": "silent"
    },
    {
      "name": "Prod and incident channels",
      "enabled": true,
      "condition": {
        "or": [
          { "field": "title", "op": "matches", "value": "#prod-*" },
          { "field": "title", "op": "matches", "value": "#incident-*" }
        ]
      },
      "alert": { "sound": "Glass", "gainDB": 6 }
    }
  ]
}
```

| Key         | Required | Meaning                                                                        |
| ----------- | -------- | ------------------------------------------------------------------------------ |
| `version`   | yes      | `1` to `5`. A rule with an alert needs `2`, one that speaks `3`, one that escalates `4`, and one with `quietWhenSnoozed` `5`. See [Versions](#versions) |
| `name`      | yes      | Shown in the Inspector and menu when the rule matches                          |
| `enabled`   | no       | Defaults to **true**: a rule you wrote runs unless you say otherwise           |
| `id`        | no, but give one | A UUID, different for each rule, such as one `uuidgen` prints in Terminal. Saving in the editor writes one. A rule whose `id` an earlier rule in the file already has is refused, so copying a rule block means giving the copy its own `id`, or deleting its `id` line. Without one, a rule gets a new id each time the file loads, so it is a new rule to every reload: a match after **Reload Rules** begins its own escalation, with its own panel row and page, instead of joining the one already going. See [A burst of matches](#a-burst-of-matches) |
| `condition` | yes      | See [Conditions](#conditions)                                                  |
| `alert`     | no       | What happens on a match. See [Alerts](#alerts). Leave it out and nothing plays |
| `escalation` | no      | What happens after the alert if it is not acknowledged. See [Escalation](#escalation) |
| `quietWhenSnoozed` | no | Defaults to **false**. `true` lets a snooze hold this rule's matches, if it makes a sound and does not end in a Shortcut. Written only when true. Needs `5`. See [Staying quiet while snoozed](#staying-quiet-while-snoozed) |

Any other key is an error, not ignored. A misspelt `"alrt"` would otherwise leave a rule quietly silent, and a misspelt `"enabeld": false` would leave it quietly on.

One thing cannot be caught: a key written twice in the same object, such as `"gainDB": 6, "gainDB": 0`. The JSON reader keeps the last one without saying so.

**Order is priority.** The first enabled rule that matches wins, and a notification only ever matches one rule. Put narrow rules above broad ones.

### Versions

The file's `version` is the oldest format that can hold its rules. SignalLadder writes it that way, and each version added one thing to the format and nothing else:

| `version` | What it added |
| --------- | ------------- |
| `1` | The rules themselves: `name`, `enabled`, `id` and a `condition`. A rule has no alert, and only marks the notifications it matches |
| `2` | `alert`: a sound, or `"silent"` |
| `3` | Speech, `speak` inside an `alert` |
| `4` | `escalation`: tiers 2 to 4 |
| `5` | `quietWhenSnoozed` |
| `6` | Three conditions: `time`, `screenLocked` and `appSent` |

This build reads versions 1 to 6. A rule that uses something newer than the version its file declares is refused, with a message that names the feature and the version it needs (the table under [When something is wrong](#when-something-is-wrong)), and the file's other rules still load. A file that declares a version above 6 loads nothing.

An older SignalLadder treats a newer file the same way, as a whole. 0.1.0, the only tagged version before 1.0, reads versions up to 3. Given a file that declares 4 or 5 it loads none of it, and its menu reads `⚠︎ Rules file needs a newer SignalLadder (format 4) — no rules are active`, or `(format 5)`. So a file that this build has saved with an escalation, or with `quietWhenSnoozed`, is a file 0.1.0 cannot use. In the same way 1.0 and 1.1 read versions up to 5, and load nothing from a file that declares 6: the menu reads `(format 6)`, and no rule in the file is active until that SignalLadder is updated or the three newer conditions are taken out and the file saved. That is by design, since a build that does not know a condition cannot apply the rule it is in, and dropping the rule in silence would be worse. A file at 1, 2 or 3 is read by both. To go back to 0.1.0, take the escalations and the `quietWhenSnoozed` keys out in the rule editor and save, which writes the oldest version that holds what is left.

## Conditions

A condition is exactly one of these:

```json
{ "field": "title", "op": "contains", "value": "deploy" }
{ "and": [ condition, condition, ... ] }
{ "or":  [ condition, condition, ... ] }
{ "not": condition }
{ "time": { "from": "22:00", "to": "07:00", "days": ["mon", "tue"] } }
{ "screenLocked": true }
{ "appSent": { "atLeast": 5, "withinMinutes": 10 } }
```

The first four ask about the notification's own text. The last three ask about what was true when it arrived, and are described under [Time, screen lock and send rate](#time-screen-lock-and-send-rate). They need `"version": 6`.

There is no condition on whether you are on call. [On-call mode](getting-started.md#on-call-mode) changes how SignalLadder checks itself and reads nothing in a rule: no rule can apply only while it is on. A condition written `{ "onCall": true }` is not read as one, and it is not ignored either. Its rule is refused with `a condition needs exactly one of "and", "or", "not", "field", "time", "screenLocked" or "appSent" — found none`, or with `unknown key "onCall" in a condition` when it sits beside another key of a condition, and the file's other rules still load. The menu's rules line warns, the status icon changes, and the rule editor opens read-only with the reason until the key is taken out by hand, so a rule that looks as if it applies on call and never does is reported and not left silent. See [When something is wrong](#when-something-is-wrong).

### Time, screen lock and send rate

These three conditions are not about what a notification says. Each is read once, when the notification is captured, and kept with it in memory, so every rule is asked about the same facts and a rule tried later in the editor is tried on what was true then. In the rule editor they are under **Add Condition on…**.

**`time`** matches when the Mac's clock is inside a stretch of the day.

| Key | Required | Meaning |
| --- | -------- | ------- |
| `from` | yes | When the stretch starts, written `"HH:MM"` on the 24-hour clock. This minute is inside it |
| `to` | yes | When it ends. This minute is not inside it, so `09:00` to `17:00` and `17:00` to `22:00` share no minute |
| `days` | no | A list from `"mon"`, `"tue"`, `"wed"`, `"thu"`, `"fri"`, `"sat"` and `"sun"`. Left out, it is every day, and the editor writes no list for every day |

The time is the Mac's own, in the time zone it is set to, so a rule follows the Mac when it travels and when the clocks change. When `to` is earlier than `from` the stretch runs past midnight and belongs to the day it starts on: `"from": "22:00", "to": "07:00", "days": ["fri"]` covers Friday night and Saturday morning up to 07:00, and not Friday morning. On the night the clocks go forward, a stretch that lies wholly inside the hour that is skipped matches nothing that night.

**`screenLocked`** is `true` to match while the screen is locked and `false` to match while it is not. SignalLadder keeps what macOS announces when the screen locks and unlocks, and asks the login session once when it starts. If neither has told it, the lock is unread, a rule takes the screen as not locked, and the Inspector row says _screen lock not read_. A row captured while the screen was locked says _screen locked_.

Two limits. SignalLadder reads banners, and macOS draws none while a Focus is on, so if a Focus or Do Not Disturb turns on when your screen locks, nothing is captured while it is locked and no rule can match, whatever its conditions: see [Check Do Not Disturb and Focus](getting-started.md#check-do-not-disturb-and-focus). And on the one Mac it has been measured on, nothing was captured while the screen was locked. On 2026-11-26, on macOS 27.3, a notification posted with the screen unlocked was captured at once, and five posted over the next four minutes with the screen locked were not captured at all, by the same watcher the app uses. Whether a Focus was on during the lock was not read, and whether those five were captured once the screen was unlocked was not seen. So on that Mac `"screenLocked": true` would have matched nothing, and until it is seen to match on yours, treat it as a condition that may never be met: do not hang an alert you depend on from it. `"screenLocked": false` is not affected, and says only that you were at an unlocked Mac. The rule editor says the same beside the condition whenever **locked** is chosen.

**`appSent`** matches when the notification's app has sent at least `atLeast` notifications in the last `withinMinutes` minutes, this one counted.

| Key | Required | Meaning |
| --- | -------- | ------- |
| `atLeast` | yes | A whole number from 2 to 100 |
| `withinMinutes` | yes | A whole number from 1 to 60 |

The count is of the app the notification came from, by the name the Inspector shows for it, and of every notification from it that SignalLadder captured, whether or not a rule matched. A repeat of one banner that SignalLadder dropped as a duplicate is not counted, and nor is a second, fuller read of a banner it has already read. A banner whose app it could not read is never counted with another. The times are held in memory only, at most the newest 100 for each app, dropped at the first notification after they pass an hour old, and are gone when SignalLadder quits, so a count starts again from nothing each time it starts. Put under `not`, it matches while an app is quiet: `{ "not": { "appSent": { "atLeast": 2, "withinMinutes": 30 } } }` is the first notification from an app in half an hour.

### Fields

Open the Inspector to see what each field actually holds for a given app. That is what it is for.

| Field      | Holds                                                                                              |
| ---------- | -------------------------------------------------------------------------------------------------- |
| `app`      | The app's display name, e.g. `Microsoft Teams`. Recovered heuristically from the banner            |
| `title`    | The banner's first line                                                                            |
| `subtitle` | The second line when there is one; empty otherwise                                                 |
| `body`     | The message text                                                                                   |
| `raw`      | Everything the banner said, unparsed. Use it when you are not sure which field something lands in  |
| `subrole`  | The banner's accessibility type, e.g. `AXNotificationCenterBanner` or `AXNotificationCenterAlert`. A persistent alert that arrives while another from the same app is still on screen reads as `AXNotificationCenterAlertStack` |

### Operators

All comparisons ignore case and accents: `microsoft teams` matches `Microsoft Teams`, `equipe` matches `Équipe`.

| `op`        | Matches when the field…                                                                | Example                                                                         |
| ----------- | -------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------- |
| `equals`    | is exactly the value                                                                   | `{"field": "app", "op": "equals", "value": "Weather"}`                          |
| `notEquals` | is anything but the value                                                              | `{"field": "subrole", "op": "notEquals", "value": "AXNotificationCenterAlert"}` |
| `contains`  | contains the value anywhere                                                            | `{"field": "body", "op": "contains", "value": "rollback"}`                      |
| `matches`   | matches the whole field as a pattern: `*` is any run of characters, `?` is exactly one | `{"field": "title", "op": "matches", "value": "#prod-*"}`                       |

`matches` covers the **whole** field: `#prod-*` means "starts with `#prod-`", and `*deploy*` means "contains `deploy`". There is no way to match a literal `*` or `?`. A wildcard never splits a character: `?` is one whole character, so `s?` does not match `ß`, even though `ß` compares equal to `ss` when written out in full.

`equals` with an empty value is allowed and useful: `{"field": "subtitle", "op": "equals", "value": ""}` means "has no subtitle".

## Alerts

```json
"alert": { "sound": "Glass", "gainDB": 6 }
"alert": { "sound": "Glass" }
"alert": { "speak": { "voice": "com.apple.voice.compact.en-GB.Daniel" } }
"alert": { "sound": "Glass", "speak": { "voice": "com.apple.voice.compact.en-GB.Daniel" } }
"alert": "silent"
```

| Alert                       | On a match                                                                                                                                                   |
| --------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `{"sound": …, "gainDB": …}` | Plays the sound. `gainDB` may be left out for 0                                                                                                              |
| `{"speak": {…}}`            | Speaks a line built from the notification. See [Speech](#speech)                                                                                             |
| `{"sound": …, "speak": {…}}` | Plays the sound, then speaks. The sound never waits for the speech                                                                                          |
| `"silent"`                  | Nothing plays, deliberately. Because the first match wins, a silent rule placed first claims its notifications, so no broader rule below can sound for them |
| _(no `alert` key)_          | Nothing plays, and the Inspector says the rule has no alert, so a rule you have not finished is never mistaken for one you meant to be quiet                 |

### Sounds

A sound is named without its extension, ignoring case. The macOS sounds are always there: Basso, Blow, Bottle, Frog, Funk, Glass, Hero, Morse, Ping, Pop, Purr, Sosumi, Submarine and Tink.

To use your own, press **Add Sound…** beneath a rule's sound in the rule editor and choose the file, or drop the file on the sound. SignalLadder copies it into your sounds folder and checks the copy: it must be audio it can play, not be silent and be no longer than 30 seconds. The file must also be 64 MB or smaller, and its name must be one a sound can have: up to 100 characters, not starting with a full stop, and with no `/`, `:` or `\`. A file that fails a check is not kept, and the editor says why; the file you chose stays where it was either way. **Show Sounds Folder** opens the folder in the Finder. You can also put the file there yourself, in

```
~/Library/Application Support/com.jamiewhite.signalladder/Sounds/
```

and name it by its file name: `Pager.caf` is `"sound": "Pager"`. AIFF, WAV, CAF, MP3 and M4A all work, up to 30 seconds long. A file of yours with the same name as a macOS sound replaces it, which is why **Add Sound…** refuses one with such a name and asks you to rename it: a file called `Sosumi` would otherwise become the sound every unplayable alert falls back to. Put there by hand, such a file still replaces the macOS sound. If you already have a sound of the name, **Add Sound…** asks before it replaces it, and every rule that names it then plays the new one.

**Edit Sound…**, beside **Add Sound…**, opens the rule's sound in the sound editor, and is off while the sound cannot be found. The window shows the sound as a waveform. You select part of it by dragging, or with the keyboard (the arrows move the playhead, Shift with them selects, Home and End go to the ends), and **Trim** keeps the selection, **Delete** removes it, **Cut**, **Copy**, **Paste** and **Duplicate** (⌘X, ⌘C, ⌘V, ⌘D) rearrange it, **Fade In** and **Fade Out** shape it, **Gain** changes the level of a selection against the rest of the sound, and **Repeat** plays the selection a number of times with a gap between. **Undo**, **Redo** (⌘Z, ⇧⌘Z) and **Reset to Original** take edits back. **Gain** is offered only for part of a sound, because every sound is level-matched when it plays (see [Loudness](#loudness)), so a gain on all of one would change nothing you could hear. Space plays the result, at the rule's gain and level-matched as an alert is, and plays it as a test: it is refused while an alert is sounding, a real alert that arrives cuts it off, and it is recorded nowhere. A sound is limited to 30 seconds when it is saved; while you edit, it can be up to 120.

The editor checks the sound as it is and tells you in a sentence when it would make a poor alert: it starts abruptly, it is under half a second, it begins or ends with silence, part of it is flattened at full level, it is over 30 seconds, or there is nothing to hear. Most have a button that mends the sound, which is an edit like any other and can be undone. The last two stop saving, and say so, until they are put right.

**Save as New** saves the result as a sound of your own, under the name in the name field. The field begins with the sound's own name and the next number nothing has, such as `Alarm 2`, and a name is not accepted that macOS has a sound of, that you already have a sound of, or that is not a name a sound can have. The rule you opened the editor from then names the new sound, as a change to the draft, which you save as you save any other. **Save** is offered only for a sound of your own, and replaces it. It asks first when any rule uses the sound, saying how many, since all of them then play the new one and the old one is not kept. A macOS sound is never replaced: its edits are always saved as a copy under a new name. Closing the window, or quitting SignalLadder, with edits that are not saved asks whether to save them as new, discard them or keep editing, and offers only the last two while saving is off.

**Make a Sound…**, between **Add Sound…** and **Edit Sound…**, makes a sound from nothing, as a pattern of pulses. It is off while a sound is being added. The sheet has six patterns to **Start from** (Steady beeps, Double tap, Two tones, Low pulses, Rapid run and One long tone) and five things to set: the **Pitch**, from 200 to 6000 hertz; a **Second pitch**, switched on with **Use a second pitch**, which every other pulse then has, and which begins a fifth above the first; the **Pulse length**, from 80 milliseconds to 2 seconds; the **Gap between pulses**, from none to 2 seconds; and the **Pulses**, from 1 to 60. **More urgent** shortens the gap to six tenths of itself, raises each pitch by a quarter and adds two pulses, and can be pressed again. The sheet says how long the pattern is. A pattern is held to 30 seconds, so a long pulse or gap lowers the number of pulses, and the sheet says what it was lowered to. A pitch under 300 hertz or over 4000 gets a sentence of advice and is not stopped. Each pulse rises and falls smoothly, so it does not click.

Opened from a rule's first alert, the sheet starts on Steady beeps: three pulses of 150 milliseconds at 880 hertz, 150 milliseconds apart. Opened from the repeat it starts on that pattern made more urgent once, and from a last alert on it made more urgent twice, and a pattern chosen from **Start from** is stepped the same way. This is because every sound is level-matched when it plays (see [Loudness](#loudness)): a louder file does not make a later step more insistent, so apart from the step's own gain it is the pattern that does.

**Play** plays the pattern at the alert's gain and level-matched as an alert is, and as a test: it is refused while an alert is sounding, a real alert that arrives cuts it off, and it is recorded nowhere. A change to the pattern stops it. **Make** saves the pattern as a sound of your own under the name in the name field, which begins as `Pulse`, `Pulse repeat` or `Pulse final` for the step the sheet was opened from, with the next number when the name is taken. Making a sound never replaces one: a name that macOS has a sound of, that you already have a sound of, or that a sound cannot have is not accepted, and **Make** is off until it is changed. The alert the sheet was opened from then names the new sound, as a change to the draft, and no other alert of the rule is changed. What is made is an ordinary 48 kHz stereo WAV in your sounds folder. Nothing is kept of the pattern it was made from, so the sheet cannot open it again, and **Edit Sound…** opens it as it opens any sound.

The sheet can also put sounds end to end. Under **Parts** it lists what the sound is made of, which begins as **This pattern** alone. **Add Sound** adds a sound of yours or a macOS sound as the last part, and **Add Silence** adds a gap, a quarter of a second long until you change it, from 50 milliseconds to 5 seconds. Each part has a button to move it earlier, one to move it later and one to remove it. The pattern can be removed too, to join sounds alone, and **Add Pattern** then puts it back; there is one pattern at most, so for two patterns in a row, make the first as a sound and add it as a part. A sound can be a part more than once, and there are 8 parts at most.

The parts play one after another and nothing plays over anything else. Where two or more parts are sounds or the pattern, each is brought to the same level first, so a quiet sound beside the pattern is not lost. A sound that is a part is the sound as it was when you added it, for as long as the sheet is open; a part that is nearly silent is raised by at most 24 dB and stays quieter than the rest. With one such part, it is left exactly as it is. A sound is read when you add it, and a sound that cannot be found, cannot be read or is longer than 30 seconds is not added, and the sheet says so. What you add is only read: the sound it came from is never changed. The whole may be 30 seconds at most. When the parts come to more, or every part is a silence, or there are none, the sheet says which and **Play** and **Make** are off until the list is changed; nothing is cut short to fit. **Play** plays the whole, and **Make** saves it as one new sound, as above. Its suggested name is `Joined`, `Joined repeat` or `Joined final`, and it too is an ordinary WAV that keeps nothing of its parts.

A part can also be a word. Under the list, type a word or a short phrase of up to 40 characters beside **Word**, choose a **Voice** and press **Add Word**, or Return while you are typing it. The voice says it once, without a sound, and what it said is added as the last part, named by the word and the voice. The voice starts as the one the alert you opened the sheet from speaks with, or the Mac's own when that alert does not speak, and the menu lists the voices the rule editor lists. The pause a voice leaves before and after a word is cut, but for a fiftieth of a second at each end, and the word is brought to the level of the other parts, whether or not it is the only one. A word can be a part more than once, and each is spoken for itself.

What you type is not kept. It names its row while the sheet is open and is gone when the sheet closes; it is not written to any file, to `rules.json` or to the log, and nothing the sheet says about a word that failed repeats it. The sound that is made holds the word as audio alone, so it plays the same after the voice is removed from the Mac or the Mac is updated. A word is not spoken while an alert is playing, and is given up if one begins; the sheet then says so, as it does when the voice is no longer installed, when its audio cannot be used, when it has not finished in 15 seconds or when it said nothing that would be heard. In each case no part is added. This is different from a rule's own speech, which reads the notification aloud each time: a word here is fixed when you make the sound.

A saved sound is an ordinary 48 kHz stereo WAV file in your sounds folder, and a rule names it as it names any sound, as `"sound": "Alarm 2"`. SignalLadder keeps its edits beside it, in a hidden folder inside the sounds folder, so that the editor can open them again; no rule reads that folder. If it is lost, or the sound is replaced outside the editor, the sound plays as before and the editor opens it as a new sound. If the edits could not be kept at the time of a save, the sound is saved and plays as it should, and the window says that the editor will open it as a new sound next time. [What the app writes and where](privacy.md#on-disk) lists each file.

Sounds are checked when the rules load, not when an alert fires, and again at each self-test, every 5 minutes on call and every 30 off, on waking and when on-call mode is switched on, from the rules in effect and without reading the file. Each rule's sound is looked up, decoded and measured. A rule whose sound does not exist, cannot be read, is silent or runs over 30 seconds stays in effect, and the menu lists it at once under a ⚠︎ line with the reason, so you find out now and not at the incident it was written for. When an alert of it would then make no sound at all, it plays Sosumi, one of the macOS sounds, in its place, and its row says so (see [What the app records](#what-the-app-records)). The same holds for a voice that is not installed. Such a rule used to be refused, and then the rules below it took its matches, so a `"silent"` rule beneath it kept the page quiet. **Reload Rules** reads the sound files again, so a sound you have replaced is picked up.

### Loudness

Every sound is level-matched: at `gainDB` 0, each one peaks at the same level, however loud or quiet its file is. (A very quiet recording is raised by at most 24 dB, so its own hiss does not become the alert. A file with no audible sound in it at all is reported when the rules load, and its rule stays in effect.) `gainDB` adjusts from there, from −40 to +12 dB. Each 6 dB doubles or halves the signal; to most ears, about 10 dB sounds twice as loud. A limiter keeps every setting from clipping.

Sounds play through the Mac's current output, at its volume. One plays at a time: a new alert cuts off one still playing, because two alarms at once are noise. The one exception protects a page: while the alert of a rule with an escalation is playing, a match on a rule without one plays nothing, and its Inspector row reads _Not played: a page was sounding_. It is not played later.

### Speech

```json
"speak": {
  "voice": "com.apple.voice.compact.en-GB.Daniel",
  "template": "{app}: {title}",
  "rate": 0.5,
  "pitch": 1,
  "gainDB": 0
}
```

| Key        | Required | Meaning                                                                                  |
| ---------- | -------- | ---------------------------------------------------------------------------------------- |
| `voice`    | yes      | An installed voice's identifier. The rule editor's voice picker lists them               |
| `template` | no       | What to say. Defaults to `{app}: {title}`                                                |
| `rate`     | no       | 0 to 1. Defaults to 0.5, the system's normal rate                                        |
| `pitch`    | no       | 0.5 to 2. Defaults to 1                                                                  |
| `gainDB`   | no       | −40 to +12 dB, like a sound's. Beside a sound, the sound's `gainDB` stays outside `speak` |

A rule that speaks needs `"version": 3`, so an older SignalLadder says the file needs a newer version rather than turning the rule away without saying why. The rule editor writes the version for you.

The template's `{app}`, `{title}` and `{body}` are filled from the notification. The default leaves out `{body}`: bodies are often long, and a long recitation is not an alert. Whatever the template, a spoken line stops at 240 characters. Anything else in braces is refused when the rules load, as is a `{` that is never closed.

A field can be empty for some notifications: `{body}` is empty on a banner with one line of text. A line that comes out empty, or only spaces, says nothing, so it is not spoken. A rule that speaks plays Sosumi in its place, and its row reads _Could not speak: the line to speak was empty for this notification; played Sosumi in its place_. A rule with a sound and speech plays its sound alone, and its row reads _Played Glass, but could not speak: the line to speak was empty for this notification_. A line of only punctuation, such as `: `, is still spoken.

Speech is level-matched like a sound, so at `gainDB` 0 a spoken alert is about as loud as a sound. Each voice is measured once, in the background, when a rule that uses it loads. Until then it speaks slightly quieter, never louder. A spoken alert usually starts within tens of milliseconds (at most about 130 ms in the recorded trials), because SignalLadder keeps its speech synthesiser ready rather than starting one per alert, which can take seconds.

The line is built from the notification, so it is as private as the notification: it is said aloud and shown in the Inspector, and never written to disk, logged or shown in the menu or the panel. A later tier that speaks builds its line the same way, from the notification SignalLadder keeps in memory while the escalation is going. The log records only how long each spoken alert took to start, and a fixed sentence when one produced no audio or did not finish in time.

To add voices, use **More Voices…** in the rule editor, which opens System Settings › Accessibility › Read & Speak (Spoken Content before macOS 26). Siri voices cannot be used by other apps, so they are never offered. A rule naming a voice that has since been removed is reported when the rules load, and stays in effect: a spoken alert whose voice is gone plays Sosumi in its place, and is never said in another voice.

### What the app records

Each matched notification in the Inspector says what was done:

| Line                                                                    | Means                                                                           |
| ----------------------------------------------------------------------- | ------------------------------------------------------------------------------- |
| _Played Glass (+6 dB)_                                                  | The sound played, at the gain the rule asked for. At 0 dB the gain is not shown |
| _Played Glass — but the Mac's sound output was muted or at zero volume_ | It played, and the Mac reported that nothing could be heard                     |
| _Silent by rule_                                                        | The rule's alert is `"silent"`                                                  |
| _Silent — this rule has no alert_                                       | The rule has no `alert` key                                                     |
| _Could not play: …_                                                     | A sound was meant to play and did not, and why                                  |
| _Spoke (Daniel)_                                                        | The line was spoken in that voice. The Inspector also shows what was said       |
| _Played Glass and spoke (Daniel)_                                       | Both parts of a sound-and-speech alert happened                                 |
| _Could not speak: …_                                                    | A line was meant to be spoken and was not, and why                              |
| _Played Glass, but could not speak: …_                                  | The sound played; the speech after it did not                                   |
| _Spoke (Daniel), but could not play: …_                                 | The speech was said; the sound before it did not play                           |
| _Could not play: …; played Sosumi in its place_                         | The rule's alert would have made no sound at all, because its sound or voice could not be found or played, so Sosumi played instead. _Could not speak: …_ begins the line when it was the voice |
| _Snoozed — no alert_                                                    | A snooze held the match: nothing was played or said, and no panel or ladder began. The row still says which rule matched. See [Staying quiet while snoozed](#staying-quiet-while-snoozed) |
| _Joined an escalation that repeats (match 3), no alert of its own_      | The match joined an escalation already running for its rule, and a repeat about to sound stood in for its alert: nothing was played or said for it, and no ladder began. See [A burst of matches](#a-burst-of-matches) |
| _Played Glass — joined an escalation (match 3)_                         | The match joined an escalation already running, and played its own alert, whose words come first. It was the third match of that escalation, counting the one that began it |
| _Already set off by an earlier read of this banner, no alert of its own_ | SignalLadder read the banner again within 1.5 seconds of its first read, with more of its text or less, and this read matched the rule the earlier read had already set off. Nothing was played or said again, and no ladder was joined or begun. An earlier row says what was done |

"Played" and "spoke" mean the app did it, not that you heard it. The app knows only whether the output reported itself muted or at zero volume.

A sound that could not play says why. Problems with the file itself are caught when the rules load, so at the moment of an alert this is almost always that the file `was not found` because it was removed since, or that `the audio engine failed`. When an alert would make no sound at all, Sosumi plays in its place, the same at every tier: _Could not play: sound "Klaxon" was not found; played Sosumi in its place_. An alert with a sound and speech that can still do one half does that half, and says which half failed. If Sosumi cannot play either, as when the output itself fails, the row keeps the failure.

The menu shows the last match with the same wording, except that a match a snooze held reads _held while snoozed_ and not the row's words, which would put a second dash in a line that has one: _Last match: On-call mentions at 10:10 — held while snoozed_. A match that joined an escalation and stayed silent reads its sentence after the dash, which has none of its own, and one that joined and played reads the alert's own words, without its number. An alert that could not play or speak, in whole or in part, or that played Sosumi in its place, also turns the status icon to its warning state and keeps its own ⚠︎ line in the menu until a later alert plays or speaks in full. A quieter match afterwards does not hide it, and a match a snooze held neither sets such a line nor clears one. Reloading rules does not clear it: a file can exist, pass the check at load, and still fail to play. While any enabled rule has a sound or speaks, the menu also warns whenever the Mac's output is muted.

## Escalation

An alert sounds once. A rule can also escalate: its own alert is tier 1, and up to three more tiers follow it, each optional. Tier 2 shows a panel, tier 3 repeats an alert, and tier 4 plays a final alert or runs a Shortcut. They go on until you [acknowledge](#acknowledging) the escalation. The rule editor sets one up from four presets or step by step ([In the rule editor](#in-the-rule-editor)), and the file below is what it writes.

```json
"alert": "silent",
"escalation": {
  "tier2": { "delaySeconds": 10 },
  "tier3": { "action": { "sound": "Hero" }, "intervalSeconds": 30, "maxRepeats": 20, "maxDurationSeconds": 600 },
  "tier4": { "afterSeconds": 120, "shortcut": "Page the on-call phone" }
}
```

| Key                        | Required    | Meaning                                                                                              |
| -------------------------- | ----------- | ---------------------------------------------------------------------------------------------------- |
| `tier2.delaySeconds`       | no          | Seconds after the match before a panel appears on screen. Defaults to 10                             |
| `tier3.action`             | yes         | The alert to repeat, in the same shape as `alert`. It cannot be `"silent"`                           |
| `tier3.intervalSeconds`    | no          | Seconds between repeats. The first comes this long after the match. Defaults to 30                   |
| `tier3.maxRepeats`         | no          | The most times it repeats. Defaults to 20. `null` means no limit                                     |
| `tier3.maxDurationSeconds` | no          | How long it keeps repeating, counted from the match, in seconds. Defaults to 600. `null` means no limit |
| `tier4.afterSeconds`       | no          | Seconds after the match before the final alert. Defaults to 120                                      |
| `tier4.action`             | one of them | A final alert, in the same shape as `alert`. It cannot be `"silent"`                                 |
| `tier4.shortcut`           | one of them | The name of a Shortcut to run instead. See [Shortcuts](#shortcuts)                                   |

Every delay counts from the match that began the escalation, not from the tier before it, so tier 4 does not wait for tier 3's repeats to end. Repeats stop at whichever cap is reached first, and a `maxDurationSeconds` shorter than one interval allows no repeat at all. When the repeats stop, the escalation stays listed until you acknowledge it, and tier 4 still runs if its time has not come.

**A cap you leave out is the default, never no limit.** A repeat you forgot to limit stops after 20 repeats or ten minutes. To remove a cap, write `null` for it, which is the only way to say it. A `null` on one cap leaves the other in force, so to repeat with no limit at all, write `null` for both. When the rule editor saves, it writes every key, `null` included, so the file says exactly what the rule does.

A rule that escalates needs `"version": 4`, and an `alert` of its own, even `"silent"`: without one, nothing would announce the match until a later tier fires. A silent alert is fine, and the ladder still starts. An escalation with no tiers is refused too.

### A burst of matches

A rule can match many times in a minute, and capture can read one banner twice. A rule with an escalation does not climb a ladder for each match: a match joins the escalation already running for its rule, so a burst is one panel row, one ladder, one count and one Shortcut page. Nothing in the file turns this on or off, and the three times below are fixed, not keys you can write.

| Time | Length | What it decides |
| ---- | ------ | --------------- |
| The quiet gap | 60 seconds | For a ladder with no `tier3`, how soon after the escalation's last match another still joins it. Each match starts it again |
| The silent-join window | 60 seconds | How near a repeat must be, or one `intervalSeconds` if that is shorter, for a joined match to play nothing of its own |
| The re-page time | 10 minutes | How long after a Shortcut run began a joined match may run it again |

**What joins.** A match joins the newest escalation of the same rule, by its `id`, that is still going and was begun with the ladder the rule has now, key for key, when either its `tier3` repeat is still going, however long the burst lasts, or it has no `tier3` and the match comes within the quiet gap. A match never joins an escalation after `maxRepeats` or `maxDurationSeconds` has stopped its repeats, after you acknowledged it or after it was missed while asleep, and then begins a new one. It never joins an escalation of another rule, or one begun with a ladder you have since changed, which runs on to its caps or until acknowledged. A rule with no `escalation` has nothing to join, and each of its matches plays its own alert. A match a snooze holds does not join one. A rule with no `id` in the file gets a new one at each load, so the next match after a reload begins its own escalation. A **Save** from the rule editor writes an `id` for every rule.

**What a joined match plays.** Its own first alert, spoken line included. It plays nothing, and its line is not spoken, only when a repeat is due within the silent-join window, that repeat is not the last `maxRepeats` or `maxDurationSeconds` allows, it is not itself silent, and something from the escalation has been heard without a fault: the last repeat if one has sounded, and otherwise the first alert. A repeat that failed, sounded into a muted output or spoke only in part is not heard, so the next match plays its own alert. A ladder with no `tier3` plays every match's alert. With `intervalSeconds` of 15 or 30 a repeat is always within the window. With 300 or 3600 a joined match is silent only in the minute before a repeat.

**Re-paging, and the owed page.** The Shortcut at `tier4` runs when `afterSeconds` has passed from the first match, once, with that match's four fields. After that:

- A match that joins runs it again, with its own four fields, when no run is still going and the last began at least the re-page time ago. A run that failed is the exception: the next match runs it again at once, inside the 10 minutes, because a page that did not go should not wait.
- A match that joins sooner is owed a page. Its notification is kept in memory, replacing an older one that was owed, and one timer runs the Shortcut with its fields once the re-page time has passed since the last run began. If a run is still going then, it looks again every 5 seconds. A run that fails while a page is owed runs the page at once.
- So an incident at 10:07 of an escalation whose Shortcut ran at 10:02, with nothing after it, is paged at 10:12, and a burst is paged no more often than every 10 minutes, apart from a page that failed.
- A match that joins before `tier4` has run is owed nothing, since `tier4` pages with the first match's fields, and neither is any match of a ladder whose `tier4` is an alert.
- Acknowledging, and a sleep long enough to end the escalation, cancel a page owed. The cap on repeats does not, because a capped escalation still runs `tier4`.

**What is counted and kept.** The panel, the menu and the Inspector count matches, from 2, and never messages. The count and the notification owed a page are in memory, and nothing of either is written to disk. The Shortcut is given no count. See [What you see](#what-you-see) and [Shortcuts](#shortcuts).

A burst is built and tested, and it has been seen once in the app: on 2026-10-13, on macOS 27.2, the live check's own rule matched five banners, and the menu showed one alert escalating that stood for five matches, as many as macOS had presented. Read the rest of what this section says as what the code is built to do, the three times above and the page owed to a match included. [A burst of matches](getting-started.md#a-burst-of-matches) says what has not been seen.

### Acknowledging

Acknowledging an escalation stops every tier still to come for it: no more repeats, no final alert, and a Shortcut that has not started will not, and it cancels a page owed to a match that joined it. It closes a burst, and the next match begins a new escalation. A Shortcut already running is not stopped. There are three ways:

- **The panel.** Each row has an **Acknowledge** button, which acknowledges that escalation.
- **The menu.** While anything is listed, its top item is **Acknowledge** when one escalation is listed, and **Acknowledge All (3)** when there are more. It acknowledges every one the menu listed when you opened it, as it listed it. The menu does not change while it is open, so an escalation that began after that is left running, with its timers and its sound, and so is one that a match joined after that, because that match is one you were not shown and may be owed a page. Both are listed the next time you open the menu, the second with its new count. The hotkey acts on everything listed, including an escalation that began while the menu was open, and a panel row's button acts on its own escalation.
- **The hotkey.** ⌃⌥⌘A, from any app, acknowledges all of them. It does nothing when nothing is listed. If SignalLadder cannot register it, it logs the status code (never any text), and the menu and the panel still work. On macOS 26.7 registering it needed no permission prompt.

When you acknowledge the last escalation still going, a sound that is playing stops, but only if the last alert to play was an escalation's, so acknowledging never cuts off an ordinary rule's alert. While others are still going, a sound that is playing finishes. A [snooze](#staying-quiet-while-snoozed) is not an acknowledgement: it holds matches that have not begun and never touches an escalation already running.

### What you see

**The panel** is a borderless window that appears over every app and every Space, full-screen apps included, in the top right corner of the screen your pointer is on. If that display is unplugged while the panel shows, the panel moves to the top right of a screen that is left. Over full-screen apps and other Spaces, that was seen in a test program on macOS 26.7, and has not yet been checked in the app itself. It does not take keyboard focus from the app in front. It is headed _SignalLadder: waiting for you to acknowledge_ and has one row per escalation, newest first, each with its own **Acknowledge** button.

The panel is navy, whatever the Mac's appearance. A row is a block in its tier's colour, orange for tier 2 and red for tiers 3 and 4, with the tier's number large at its start, the rule's name, and one line beneath the name:

```
2   On-call mentions
    since 10:42

3   On-call mentions
    since 10:42 — repeat 03/20

3   On-call mentions
    since 10:42 — 7 matches — repeat 03/20
```

A row whose alert did not reach you as the ladder meant has no colour. It has a white line round it and a struck-through bell where the number would be, and says its tier in words:

```
On-call mentions
since 10:42 — tier 4, repeat 20/20, no longer repeating — its Shortcut failed

On-call mentions
since 10:42 — missed while asleep
```

A row names the rule, when it started, how many matches it stands for once a burst has joined it, and how far it has climbed, and never what the notification said: the panel can be seen by anyone who can see your screen. Times and counts are in fixed-width figures, and a count of repeats is as wide as its limit, so a row does not shift as it counts. Without a limit on repeats, a row reads _repeat 3_. VoiceOver is told each row as one line, with its tier in words: _Acknowledge: On-call mentions — since 10:42 — tier 3, repeat 3 of 20_. The line round a fault is heavier with Increase contrast or Differentiate without colour switched on. The panel appears when a rule's tier 2 fires, so a ladder with no tier 2 has no panel, and the menu still lists it. It shows the six newest rows, and counts any more on a last line that says how to acknowledge them all. It stays until every row on it is acknowledged.

**The menu.** While anything is listed, **Acknowledge** heads the menu. Beneath it come the lines that apply, the ⚠︎ line first: _⚠︎ On-call mentions at 10:44: the Shortcut "Page me" is not installed_ for a Shortcut that did not run, then _2 alerts escalating_, or _3 alerts escalating (14 matches)_ when matches have joined them, and _1 alert missed while asleep_. The ⚠︎ line stays until that same Shortcut starts again, even with nothing listed, and then it heads the menu on its own. A later escalation can start it, or **Test Shortcut** in the rule editor can. A different Shortcut starting does not clear it, nor does reloading the rules, nor does changing the rule to name another Shortcut. Quitting SignalLadder does, because the line is held in memory. See [Shortcuts](#shortcuts). The menu never shows what a notification said.

**The icon.** While an alert is escalating, the menu-bar icon is a capsule in its tier's colour: amber for tier 1, orange for tier 2 and red for tiers 3 and 4. It holds the tier's number, and the repeats once there are any, in fixed-width figures, as _2_ or _3 04/20_. It grows once, when the first repeat comes, and then keeps its width as the count rises, up to 99 repeats where there is no limit. With more than one escalating it shows the one that has climbed furthest. Every 0.8 seconds it alternates with the same capsule in navy with coloured figures, and with Reduce motion switched on it holds still. VoiceOver is told _SignalLadder — alert escalating, tier 3, repeat 4 of 20_. A problem's slashed bell takes precedence, and an escalation takes precedence over a [snooze](#staying-quiet-while-snoozed)'s moon, the tray that stands for what a snooze held and the bell with a filled badge that [on-call mode](getting-started.md#on-call-mode) shows.

**A repeat or a final alert that could not sound** is reported exactly like a first alert that could not: a ⚠︎ line in the menu and the slashed bell, until a later alert plays. A Shortcut that did not run is held apart, so a repeat that plays later does not clear it.

**The Inspector.** A row whose rule escalated gains a line under its alert line, such as:

- _Escalating — reached tier 3 — repeated 3 of 20_
- _Escalating — 7 matches — reached tier 3 — repeated 3 of 20_, on the row of the match that began the escalation, once a burst has joined it
- _Acknowledged at 10:45:12 — reached tier 3 — repeated 4 of 20_
- _Escalating, no longer repeating since 10:52:30 — reached tier 3 — repeated 20 of 20_
- _Missed while asleep, found on waking at 03:12:44 — reached tier 2_, with _, seen at 07:30:01_ once you have acknowledged it

It goes on to say what the last tier did: _final alert: Played Hero_, _Shortcut “Page me” started_, or _Shortcut did not run: the Shortcut "Page me" is not installed_. When the latest repeat could not sound, or sounded into a muted output, it adds _last repeat: Could not play: …_. The line is in the darker label colour, and heavier, when something in it needs your attention. Like the alert line, it never shows what was spoken.

### Missed while asleep

If the Mac sleeps for more than 5 minutes while an escalation is going, the escalation ends as _missed while asleep_ when the Mac wakes. No later sound fires: after hours asleep, a repeat or a final alert would be stale. A Shortcut is different. It is the step meant to reach you away from the Mac, and a Mac that slept says you may be. A tier 4 Shortcut that had not run, or the page owed to a match that joined, runs once, at once, on waking, even if its delay had not run out by the clock, since the ladder ends there and would never run it later. The row says what it did: _Missed while asleep, found on waking at 03:12:44 — reached tier 4 — Shortcut “Page me” started_. A Shortcut that had already run is not run again, and if a run was still out when the Mac slept, the page owed behind it runs when that run has reported, unless you have acknowledged it by then. It stays on the menu, and on the panel where its tier 2 had appeared, until you acknowledge it. A shorter sleep resumes the ladder.

SignalLadder works out how long the Mac slept as the time that passed on the clock, less the time the Mac was awake. Apple documents that the awake time does not count sleep, but this has not yet been checked on a Mac that sleeps. A clock set forward by more than 5 minutes would look the same.

### Keeping the Mac awake

While any tier is still to fire, or a page is owed to a match that joined a burst, SignalLadder asks macOS not to let the Mac sleep on its own, and lets go once none is. An escalation that is only still listed, with nothing left to fire, does not hold it. It does not keep the display awake. That request has not yet been tested on a Mac that can sleep. [On-call mode](getting-started.md#on-call-mode) makes a separate request of its own for as long as the mode is on, which an escalation ending does not release.

### Shortcuts

Tier 4 runs a Shortcut with `/usr/bin/shortcuts run`, and in a long escalation that a burst has joined it can run again: see [A burst of matches](#a-burst-of-matches). Each run is given a file, `input.json`, that holds exactly four fields of the notification that caused it, and nothing else: no raw text, no time, no banner type and no count of matches.

```json
{
  "appNameGuess": "Example Chat",
  "title": "Alex Example mentioned you",
  "subtitle": "",
  "body": "Placeholder body text"
}
```

The file is the one place SignalLadder itself writes notification text to disk. It sits in a folder of its own that only you can open, inside `com.jamiewhite.signalladder.shortcut-input` in the Mac's temporary folder, and only you can read or write the file. It is deleted the moment the Shortcut's process ends, however long that takes. Anything a crash or a quit left behind is removed when SignalLadder starts and when it quits. What the Shortcut then does with the text is up to the Shortcut you wrote.

**Test Shortcut** in the rule editor runs the Shortcut the same way, and for real: a Shortcut that messages someone will message them. It writes the same file, but with a made-up notification whose four fields say plainly that it is a test: the app name is _SignalLadder (test)_ and the title is _TEST: not a real notification_. No notification you received reaches it. Your Shortcut can tell a test from a page by those fields.

SignalLadder never waits for a Shortcut. It counts one as started if it is still running after 1 second, or if it exits without an error. If it stops with an error within that second, the run is reported as failed, in SignalLadder's own words, such as _the Shortcut "Page me" is not installed_ or _the Shortcut "Page me" stopped with exit code 1_. A missing Shortcut is recognised from the English wording of the `shortcuts` command, so on a Mac set to another language it is reported by its exit code instead. What the Shortcut itself printed is never shown or logged. Tier 4 runs once and does not retry a failure. A match that later joins the same escalation does run the Shortcut again, at once when the last run failed, and so does a page that was owed, as [A burst of matches](#a-burst-of-matches) says. One that stops with an error after that second is reported once more, as failed: _the Shortcut "Page me" started, then stopped with exit code 1_. It is held as any failure is, until that Shortcut starts again, and if a joined match is owed a page it is sent at once. Every timer still counts from the start, and the run is not tried again for it.

A Shortcut's name is checked when the rules load, and again at each self-test, every 5 minutes on call and every 30 off, on waking and when on-call mode is switched on, against the Shortcuts app's own list, and must match a Shortcut there exactly, including capitals, spaces and punctuation. A rule naming one that is not there is not refused. It stays in effect, first alert and repeats included, and tier 4 still tries the name when it fires. The check says so where you will see it, so a misspelt name is found now rather than when it is needed:

- The menu shows _⚠︎ 1 Shortcut name was not found — the rule using it is still in effect_ under the rules summary, with a line for each rule beneath it, such as _Rule "On-call mentions": its final alert's Shortcut "Page me" was not found in the Shortcuts app — …_.
- The status icon turns to the slashed bell, as it does for a problem.
- The rule editor says so beside the name field, as advice and not as a problem.

If the name really is wrong, the run fails when it is needed, and the failure is held as _Shortcut did not run_ (see [What you see](#what-you-see)). The check is exact because whether `shortcuts run` forgives a difference in capitals was not measured. So it can warn about a name that would have worked, which is why the warning says the rule is still in effect. A Shortcut you make afterwards is found when you choose **Reload Rules** (⌘R) or **Save**, which also updates the menu, and in the rule editor when you press **Test Shortcut**, which lists them again for the editor only and leaves the menu's line where it is. The Shortcuts are listed, with `/usr/bin/shortcuts list`, only when a rule names one, and the list is never logged. If it cannot be read within a second, the name is not checked, nothing in the menu says so, and SignalLadder finds out whether the Shortcut exists by running it. A blank name is always refused, and the whole rule is off until it is fixed.

A held _Shortcut did not run_ is cleared only by a start of that Shortcut, with the same name to the letter, capitals and spaces included: _Page Me_ is not _Page me_. Another Shortcut starting is no evidence about it, so it does not clear it, and neither does reloading the rules. A successful **Test Shortcut** of that name clears it, and so does a later escalation, or a later run in the same burst, that starts it. If you fixed the failure by changing the name in the rule, the failure was recorded under the old name, so testing the new name does not clear it. The ⚠︎ line and the slashed bell stay until the old name starts again, or until you quit SignalLadder. A record of a page that did not reach your phone goes only with a start, or with a quit.

`/usr/bin/shortcuts` is the only other program SignalLadder runs, and only for a Shortcut that a rule names, in the file or in the rule editor: to list the Shortcuts, to run one as a rule's last step, and to run one when you press **Test Shortcut**.

### In the rule editor

The editor shows and edits a rule's ladder. In **Then**, **If I don't acknowledge** is a choice of four:

| Choice      | The ladder it writes                                                                                                   |
| ----------- | ---------------------------------------------------------------------------------------------------------------------- |
| **Off**     | None. Nothing happens after the first alert, and the rule has no `escalation` key                                      |
| **Gentle**  | Tier 2 only: after 10 seconds a panel stays on screen until you acknowledge it                                         |
| **On call** | The defaults above: the panel after 10 seconds, then the first alert's sound again every 30 seconds, up to 20 times or 10 minutes |
| **Wake me** | The panel after 5 seconds, then the same every 15 seconds, with no limit on repeats and no time limit, until you acknowledge it |

**On call** here is a ladder, and is not [on-call mode](getting-started.md#on-call-mode), the switch in the menu. While **On call** is the choice, a note under the choices says _On call applies whenever this rule matches, whether or not On-call mode is on._ The other choices have no such note. The switch changes how often SignalLadder checks itself, how long its beep goes on, what it holds against sleep and what it lists in its check window. It changes nothing a rule can read, and it never decides whether a rule matches or what a ladder does.

A sentence under the choice says what the ladder does, in words, whatever the ladder is. For Wake me, and for any repeat with neither limit, it adds that the repeat keeps sounding, and keeps the Mac awake, until you acknowledge it. Those are the editor's own words. The part about the Mac is a request to macOS that has not yet been tested on a Mac that can sleep: see [Keeping the Mac awake](#keeping-the-mac-awake).

A preset is only a quick way to fill in the ladder. The file always holds the explicit ladder, written as above, and never a preset's name. The editor works out which preset a ladder is from its numbers, and ignores which alert the repeat plays and whether tier 4 is there, so choosing another sound or adding a Shortcut does not turn **On call** into **Custom**. Any other ladder shows as **Custom**, which is offered only while the ladder is custom or you have set a custom one aside. A preset keeps a repeat you have already chosen. Failing that, it repeats the first alert's sound without its speech, or its speech if the alert only speaks, or the default sound at 0 dB if the first alert is silent. It never adds a Shortcut, and choosing one leaves a Shortcut you have added where it was. Choosing a preset is not offered while the rule has no first alert, because it would either make a rule the loader refuses or choose Silent for you. Choose what plays first, and Silent is fine.

Beneath the presets the ladder is four capsules, **Tier 1** to **Tier 4**, filled in the tier's colour for a tier the rule has and outlined for one it has not. Click one to see its controls. Tier 1 is the first alert. Each of tiers 2 to 4 has a switch:

- **Tier 2** has its delay.
- **Tier 3** has the alert it repeats, a sound or speech, with **Test Sound** or **Test Speech**, and the interval and the two limits, each with a **No limit** box.
- **Tier 4** has its delay and a choice of **Alert** or **Shortcut**. A Shortcut has its name, **Test Shortcut** and the result of the test.

Beneath the ladder, and not part of it, is one more switch, **Stay quiet while I have snoozed**, with a caption that says what a snooze does for the rule on show. It is not a tier, and no preset and no control of the ladder changes it. See [Staying quiet while snoozed](#staying-quiet-while-snoozed).

Delays and intervals are typed in seconds, with a caption in minutes once they reach a minute. What you type is written only when you edit it: a value you did not touch is never rewritten, even one the controls would not write, such as an interval of 0 from a hand-written file, which the editor shows as it is and lists as a problem. Switching a tier off, or a limit to **No limit**, keeps what it held, so switching it back on restores your numbers and not defaults. That is remembered while the rule is selected and the editor is open, and is not saved.

**Off** removes the ladder at once, and the sentence says how to bring it back: a preset, or **Custom** if it was a custom ladder. When the ladder holds a Shortcut, **Off** asks first: the sentence becomes _Remove this ladder, including the Shortcut “Page me”?_, with **Remove** and **Keep** beneath it, and the choice stays where it was until you answer. It is not a dialog. The phone page is the alert that matters most, and a Shortcut's name is easy to lose. **Remove** sets the whole ladder aside as the Custom ladder, so choosing **Custom** brings it back with its Shortcut.

**Test Shortcut** runs the named Shortcut for real, with a test notification (see [Shortcuts](#shortcuts)), and shows beside the button _Started “Page me”_ or the reason it did not start. It tests the name in the field, saved or not. It is not offered while a test is running or the name is blank. A start clears a held _Shortcut did not run_ of the same name and of no other. A test that fails is shown beside the button and never held in the menu, since it may be a typo in a draft you are still editing.

A ladder's problems are listed under the rule, as for any other, in the loader's words, which use file terms such as `tier3` and `null`. A ladder the editor cannot read at all, such as a misspelt key or a tier 4 with neither an action nor a Shortcut, makes the editor open read-only, with the reason, as any rule it cannot read does. To change that ladder, edit `rules.json` (**Open Rules File in Text Editor…**) and choose **Reload Rules** (⌘R).

**A file that declares too old a version.** If `rules.json` says `"version": 3` and holds a ladder, the loader refuses that rule, and the editor says the same under it, in the loader's words. The same holds for an alert in a `"version": 1` file, for speech in a `"version": 2` file and for `quietWhenSnoozed` in a file that declares less than 5. **Save** is available although you changed nothing, because without it the rule could not be fixed from here. The bar reads _rules.json declares version 3 but holds a rule that needs 4, so that rule is not running — Save writes version 4 and puts it into effect_. For a rule that is switched on, and for a rule below it, the dry-run says _Not in effect until you save_. For a rule with `quietWhenSnoozed` in a version 4 file, the bar reads _rules.json declares version 4 but holds a rule that needs 5, so that rule is not running — Save writes version 5 and puts it into effect_. Once the rule is edited, or the file saved, the problem goes with its cause.

What the controls decide and say is tested. The controls were drawn and driven in a test program outside the app, and have since been seen in SignalLadder itself, but their live checks are still to do, so read what they write in `rules.json` the first time you use them.

## Staying quiet while snoozed

The menu's **Snooze** item quiets rules for a while, for a meeting. It holds a rule only if you opted that rule in with `quietWhenSnoozed`, which is off unless you set it:

```json
{
  "name": "On-call mentions",
  "condition": { "field": "title", "op": "contains", "value": "mentioned you" },
  "alert": { "sound": "Glass" },
  "quietWhenSnoozed": true
}
```

| Key | Required | Meaning |
| --- | -------- | ------- |
| `quietWhenSnoozed` | no | `true` or `false`. Absent, `null` and `false` all mean false. Written only when true. A file with it needs `"version": 5` |

**When a match is held.** A match is held only while a snooze is running, and only when its rule has `quietWhenSnoozed` set to `true`, is switched on, makes a sound or speaks, and does not end in a Shortcut. Making a sound counts on the first alert or on a later tier, a repeat or a final alert, and a Shortcut at `tier4` counts as ending in one even when its name is blank. A held match plays nothing, says nothing, shows no panel and starts no ladder, and the whole rule is held, its escalation included. It is counted, and it is not played again when the snooze ends. The rule still matches: the Inspector row reads _Matched …_ and then _Snoozed — no alert_, so a held page is not mistaken for one that matched no rule, and the menu counts it by the rule's name, as _6 matches held while snoozed: On-call mentions ×2, Team chatter ×4_, until you dismiss that line. What is counted is matches, and the file that keeps the counts holds whole numbers by rule `id` and never a name or any text a notification said.

**What is never held.**

- A rule without the key set, a rule that makes no sound (a `"silent"` rule, one with no `alert`, one whose only step is a Shortcut) and a rule that is switched off.
- A rule whose last step is a Shortcut, whatever its key says. The Shortcut is the page that reaches someone away from the Mac, so a snooze never swallows it. The key is kept in the file and is ignored while `tier4` is a Shortcut, and it counts again once the Shortcut is taken away.
- An escalation already running. A snooze holds matches that have not begun, and acknowledging is still how you stop one that has.
- SignalLadder's own self-test, its own banners and its health alarm.

**In the rule editor,** **Stay quiet while I have snoozed** sits beneath the ladder, off for every rule. No preset sets it, because a rule that is opted in to being silenced must have been opted in on purpose, and **Off**, **Gentle**, **On call** and **Wake me** leave it as it was. A caption beneath it says what a snooze does for that rule, and says plainly when the box does nothing, for a rule that makes no sound or runs a Shortcut. Duplicating a rule copies the key with the rest of the rule. [Snooze for a meeting](getting-started.md#snooze-for-a-meeting) has the sentences.

**The version.** `quietWhenSnoozed` is the one key that needs `"version": 5`, and a file is written at 5 only when some rule has it set. A rule that has it in a file that declares less is refused with one message that names the key and 5, even when the rule also speaks and escalates in a file that says 1. The rule editor says the same, offers **Save** for a rule you have not changed, and writes 5. A value that is not `true`, `false` or `null` is refused with its place, and a misspelt key is refused by name, never read as off. A build that reads only older versions refuses a whole version 5 file with its newer-version message ([When something is wrong](#when-something-is-wrong)) and runs none of it. 0.1.0 reads versions up to 3, so it does the same for any file this build writes at 4 or 5: see [Versions](#versions).

Snooze is built and tested. In the app, on 2026-10-05, on macOS 26.7.1, on a build of the snooze branch, the editor showed the box unticked and a snooze started from the menu saved its end, but no rule was ticked. On 2026-10-13, on macOS 27.2, the live check put a rule with `quietWhenSnoozed` into `rules.json` itself, raising `version` to 5, and started a 15-minute snooze: the app took the file, and the menu showed the snooze and counted the rule's one match as held. Ticking the box in the editor and saving have still not been seen, so read the file the editor writes the first time you use it.

## Muting the source app

An alert is only useful if it is the app's only voice. Until Teams' own notification sound is off, every Teams alert plays on top of Teams' ping.

Whenever an enabled rule has a sound or speaks, the menu lists the apps it reaches. This list is in the menu only, which you open with a right-click on the icon, or a click holding Option or Control, and not in the popover. It holds every app such a rule names with `app equals`, plus any app that has set one off since SignalLadder started. The item is titled with the apps still to do, _⚠︎ Not confirmed muted: Microsoft Teams_. For each app:

1. **Open Notification Settings for …** goes straight to that app in System Settings. If SignalLadder cannot find the app, or finds two apps with that name, it shows the name to look for and opens the Notifications list instead.
2. Turn off the app's notification sound there.
3. Back in the menu, choose **I've Turned Its Sound Off**.

Nothing can check that last step. macOS keeps notification settings where other apps cannot read them. So the tick records your word, and the menu calls it that: _confirmed muted_, not _muted_. If you ever hear two sounds for one notification, the Inspector row shows which one was SignalLadder's.

The same menu covers **Do Not Disturb** and other Focus modes. Banners are not drawn while one is on, so nothing can be captured. Check whether one turns on when your screen locks.

## When something is wrong

A broken rule never silences the others. The menu shows a warning, the status icon changes, and each problem is listed by position and name:

```
⚠︎ Rules: 2 active — 1 could not be used
    Rule 3 ("Typo"): Cannot initialize Operator from invalid String value startsWith at rules[2].condition.op
```

A rejected rule that is switched off could never have paged you, so it is listed and counted but is no warning: the line has no ⚠︎, the icon does not change and the on-call check does not mention it. A rejected rule that is on, or too malformed to read its setting from, warns as above.

If every rule that is on is refused, and you used **Reload Rules** while rules were running, those rules keep running instead, and the menu says so: `⚠︎ Rules: 1 could not be used — keeping the earlier rules: 3 active`, with the refused rules beneath. A refused rule that is switched off does not count, so a file with every rule off, some of them refused, is what runs, and the rules that were running stop. A refused rule too malformed to read its setting from counts as on. Fix them and reload, and the file is what runs. At launch nothing was running, so such a file leaves no rule active.

The table gives each message as the loader words it, after the `Rule 3 ("Typo"): ` that begins its line. A message that ends in a place, such as `at rules[2].condition.op`, counts from 0, so `rules[2]` is the third rule, and `…` stands for a list or a detail that varies. A few messages are macOS's own, such as the one about `startsWith` above, and their words can differ a little between versions.

| Message | Means |
| ------- | ----- |
| `not valid JSON: …` | A syntax error; the detail says where when it can, with the line and column. The menu reads `⚠︎ Rules file could not be read — no rules are active`, and **no rules are active** until it is fixed. Found on **Reload Rules** while rules are running, it reads `⚠︎ Rules file could not be read — keeping the earlier rules: 2 active` instead: the rules that were running keep running, and the file is not in effect until it is fixed |
| `"version" must be 1 or higher, found 0` | The file's `version` is below 1. As for a syntax error, the file is not in effect until it is fixed |
| `missing "op" at rules[0].condition.and[1]` | That condition has no `op` key |
| `a condition needs exactly one of "and", "or", "not", "field", "time", "screenLocked" or "appSent" — found none at rules[0].condition` | The object is none of the seven kinds, as `{}` is. A condition written `{"onCall": true}` is refused with this message too: there is no such condition. See [Conditions](#conditions) |
| `a condition needs exactly one of "and", "or", "not", "field", "time", "screenLocked" or "appSent" — found "and" and "or" at rules[0].condition` | An object mixes two kinds of condition |
| `unknown key "onCall" in a condition — expected "field", "op", "value" at rules[0].condition` | A key that is not part of the kind of condition the object is, here `onCall` beside a `field`. After `and`, `or` or `not` the list reads `expected "and"`, `"or"` or `"not"` |
| `an "and" group is empty, so it would match everything` | Rejected: a half-written rule would fire on every notification |
| `an "or" group is empty, so it could never match` | Rejected: the rule could never fire |
| `"body contains" has an empty value` | Rejected: an empty `contains` or `matches` never does what was meant |
| `its "id" is already used by rule 1 — give it an id of its own, or delete its "id" line and one is made when the file loads` | An earlier rule in the file has the same `id`, here the first, counted from 1 as the line's `Rule 2` is. Usually a rule block copied with its `id`. Every rule with the `id` after the first is refused, and the first loads as it is. Without this, the rule editor and an escalation would take the copy for the first rule: the editor would change or delete the first, and a match of the copy would join its escalation. The rule editor opens read-only, with the reason, until the copy has its own `id` or none. A rule refused for another reason keeps its `id` for this, so its copy is refused too |
| `it has no name, so nothing could say which rule matched` | Rejected: nothing could say which rule matched |
| `unknown key "alrt" in a rule — expected "id", "name", "enabled", "condition", "alert", "escalation", "quietWhenSnoozed" at rules[0]` | A misspelt or unsupported key. Rejected rather than ignored |
| `unknown key "afterSeconds" in "tier2" — expected "delaySeconds" at rules[0].escalation.tier2` | Tier 2's key is `delaySeconds`. `afterSeconds` is tier 4's |
| `alerts need "version": 2 — an older SignalLadder reading this file would silently drop every alert in it` | The file says `"version": 1` and this rule has an alert. Change the version to `2`, or press **Save** in the rule editor, which writes the version the rules need |
| `sound "Glas" was not found — available: …` | A warning, not a refusal: the rule stays in effect, and an alert of it that would make no sound plays Sosumi in its place. The menu lists it as `Rule "On-call mentions": …` under a ⚠︎ line. No sound of that name, in either the macOS sounds or your Sounds folder |
| `sound "Pager" could not be read: …` | A warning, as above. The file is there but is not audio SignalLadder can decode |
| `sound "Pager" is silent` | A warning, as above. The file has nothing audible in it |
| `sound "Pager" is longer than 30 seconds` | A warning, as above. An alert is a sound, not a recording. Trim it |
| `gainDB 20 is outside -40…+12 dB` | Rejected rather than clamped: a rule should play at the level you read in it |
| `its alert names no sound` | `"sound": ""` |
| `an alert is "silent", {"sound": …} or {"speak": …} — found "loud" at rules[0].alert` | The only word an alert can be is `"silent"` |
| `an alert needs "sound", "speak" or both at rules[0].alert` | The alert object has neither |
| `"gainDB" sets a sound's level, and this alert has no sound — a spoken alert's gain goes inside "speak" at rules[0].alert` | A spoken alert's gain goes inside `"speak"` |
| `speech needs "version": 3 — an older SignalLadder reading this file would reject the rule without saying why` | The file says `"version": 1` or `2` and this rule speaks. Change the version to `3`, or press **Save** in the rule editor |
| `voice "…" is not installed — choose another in the rule editor, or add it in System Settings › Accessibility › Read & Speak (Spoken Content before macOS 26)` | A warning, as for a sound: the rule stays in effect, and a spoken alert that cannot speak plays Sosumi in its place. Choose another voice in the rule editor, or add it in System Settings |
| `its spoken alert names no voice` | `"voice": ""` |
| `its spoken template is empty` | `"template": ""` |
| `its spoken template has {sender}, which is not a placeholder — use {app}, {title} or {body}` | Only `{app}`, `{title}` and `{body}` are filled in |
| `its spoken template has a "{" that is never closed` | Most likely a placeholder missing its `}` |
| `speech rate 1.5 is outside 0…1` | Rate runs from 0 to 1, and pitch from 0.5 to 2, which has a message of its own: `speech pitch 3 is outside 0.5…2` |
| `escalation needs "version": 4 — an older SignalLadder reading this file would reject the rule without saying why` | The file says a lower version and this rule escalates. Change the version to `4`, or press **Save** in the rule editor |
| `a time, screenLocked or appSent condition needs "version": 6 — an older SignalLadder reading this file would reject the rule without saying why` | The file says a lower version and this rule has one of the three conditions. Change the file's `"version"` to `6`, or save from the rule editor, which writes the version the rules need |
| `a "time" condition starts and ends at 09:00, so it could never match` | `from` and `to` are the same time. Give the stretch an end |
| `a "time" condition names no days, so it could never match` | `days` is an empty list. Name the days, or leave `days` out for every day |
| `"from" must be a time of day written "HH:MM", such as "09:00" — found "9:00"` | A time is two digits, a colon and two digits, on the 24-hour clock, from `00:00` to `23:59` |
| `"appSent" atLeast 1 is outside 2 to 100`, or `"appSent" withinMinutes 61 is outside 1 to 60` | The count or the minutes is outside what a rule may ask |
| `quietWhenSnoozed needs "version": 5 — an older SignalLadder reading this file would reject the rule without saying why` | The file says a lower version and this rule has `quietWhenSnoozed`. Change the version to `5`, or press **Save** in the rule editor. A rule that also speaks and escalates in a version 1 file is told this and nothing else |
| `Expected to decode Bool but found a string instead. at rules[1].quietWhenSnoozed` | `quietWhenSnoozed` is `true` or `false`, and `null` or no key means false. A value such as `"yes"`, `1` or `"true"` is refused with its place, and the file's other rules still load. The words before _at_ are macOS's and can differ a little between versions |
| `it has an escalation but no alert — give it at least a silent alert, or remove the escalation` | Give the rule an `alert`, even `"silent"` |
| `its escalation has no tiers, so it would start and never climb — add "tier2", "tier3" or "tier4", or remove it` | `"escalation": {}` |
| `delaySeconds in "tier2" must be more than 0, found 0` | Every delay and interval must be more than 0 |
| `maxRepeats in "tier3" must be at least 1, found 0 — use null for no limit` | `maxRepeats` must be at least 1, and `maxDurationSeconds` more than 0 (its message reads `maxDurationSeconds in "tier3" must be more than 0, found 0 — use null for no limit`). Write `null` for no limit |
| `its repeat is silent, so it would repeat nothing — give it a sound or speech, or remove "tier3"` | A repeat must sound or speak. To have no repeat, leave `"tier3"` out |
| `its final alert is silent, so it would do nothing — give it a sound, speech or a Shortcut, or remove "tier4"` | The same for tier 4 |
| `"tier4" needs "action" or "shortcut" at rules[0].escalation.tier4` | Tier 4 does one or the other: give it exactly one |
| `"tier4" has both "action" and "shortcut" — it does one or the other at rules[0].escalation.tier4` | Remove one of them |
| `missing "action" at rules[0].escalation.tier3` | A repeat needs the alert it repeats |
| `maxRepeats must be a whole number, or null for no limit — found 2.5 at rules[0].escalation.tier3.maxRepeats` | A number of repeats has no fraction |
| `its final alert names no Shortcut` | `"shortcut": ""` |
| `its final alert's Shortcut "Page me" was not found in the Shortcuts app — the name must match one there exactly, including capitals, spaces and punctuation` | A warning, not a refusal: no Shortcut has exactly that name, and the rule stays in effect. The menu lists it as `Rule "On-call mentions": …` under a ⚠︎ line. Check the spelling and capitals in the Shortcuts app, and press **Test Shortcut** in the rule editor |
| `its repeat's sound "Glas" was not found — available: …` | A later tier's alert is checked like the first, and the message says which tier. So are its voice and levels. A rule's sounds and voices make one warning, their messages joined with `; ` |
| `⚠︎ Rules file needs a newer SignalLadder (format 7) — no rules are active` | The file declares a version above 6, so it was written by a newer build. Nothing is loaded rather than misread. The number is the one the file declares. Found on **Reload Rules** while rules are running, it ends `— keeping the earlier rules: 2 active`, and those keep running |

## Testing a rule before you trust it

**In the rule editor**, every rule is tried as you edit it on the notifications SignalLadder is holding in memory, up to the last 50. Under the rule you see:

- _In this draft: matches 3 of the last 50 notifications_, and which ones.
- Any that a rule higher in the list would take first (first match wins), with **Move Above** to put this rule ahead of it.
- Whether any of it is in effect yet: _Not in effect until you save_, _this rule is switched off_, or _this rule has problems_.

**Test Sound** plays the rule's sound exactly as the alert would, at its gain. It never plays over a real alert, and it is not recorded anywhere.

**Test Shortcut**, in tier 4 of a ladder, really runs the Shortcut you named, with a test notification, so that you find out before an incident whether its name is right. See [In the rule editor](#in-the-rule-editor).

**By hand**:

1. Let some real notifications arrive, or open the Inspector (⌘I) to see what is already there.
2. Write or edit a rule and save.
3. **Reload Rules** (⌘R).

Every notification already in the Inspector is re-checked against the new rules. The menu shows **Current rules match _n_ of the last _m_**, and each row whose verdict changed shows a blue line: _Current rules would match …_ or _Current rules would match nothing_.

That blue line is a preview. The line above it still says what actually happened when the notification arrived. A preview never rewrites the record, and it never plays anything or starts a ladder: only a match on arrival sets off an alert.

To try a sound safely, write the rule without an `alert` first and watch what it matches. Add the alert once the matches are right.
