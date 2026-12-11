# M9: the sound editor, phase 2

> **Status:** plan, written on 2026-12-10 from `main` at 1f74f86 (1.4.0 in the making, 1.3.0 published that day). Nothing in it is built.

**Mode:** standalone. The inputs are [the phase 1 plan](2026-11-26-m8-sound-editor.md), whose _Not in this plan_ names what phase 2 is, a read of phase 1 as merged, and three designs made independently from it and compared: one for the smallest safe step, one from what someone on call wants of a sound, and one from the recipe's format.

**Inputs taken as given:** work type is a new feature, with one new sheet. Risk tolerance is conservative, as for phase 1: this app pages people, and what is built here writes into the one folder its alert sounds are read from. Phase 1 is merged and has been read in the running app through the Accessibility API, but none of its human checks is ticked and nobody has yet judged a sound it made by ear.

**Goal:** make an alert sound from nothing, as a pattern of pulses you choose; get a more urgent version of it for the later tiers of a rule's ladder; put two sounds end to end; and put a spoken word in a sound. All of it without a new file format, a change to `rules.json`, or any new way for a sound that plays today to be lost.

## What it is, and what it is not

Phase 1 edits a sound you have. Phase 2 makes one. What it makes is an ordinary sound in your sounds folder, the same as one you added, and from then on it is edited, named by rules and played exactly as any other.

| You can                                | How                                                                                                           |
| -------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| Make a sound from nothing              | **Make a Sound…**, beside **Add Sound…**: pitch, pulse length, gap and count, with a second pitch if you like |
| Hear it before it exists               | **Play** in the sheet, at the level an alert would have. Nothing is written until **Make**                    |
| Get a more urgent one for a later tier | Opened from tier 3 or tier 4, the sheet starts from a faster, higher pattern and suggests a name that says so |
| Put two sounds end to end              | Phase 2b: a list of parts, each a sound of yours, a pulse pattern or a silence, made into one new sound       |
| Put a word in a sound                  | Phase 2c: a part that is a word, spoken once by a voice of the Mac's and kept as audio                        |

What it is not: a second layer. Two sounds are never played over one another. See Ruling 4.

## Owner decisions

Each was put to the owner on 2026-12-10 with the other choice beside it, and the owner chose each as it stands here. O4 was not asked by itself: it follows from the order chosen in O1.

- **O1. Phase 2 is built in three parts, and the first is the pulse designer with the tier versions.** 2a is Tasks 1 to 6. 2b, joining sounds, and 2c, the spoken word, each follow once the part before has been tried in the app. _Otherwise:_ all four at once, which is three times the change to check by ear in one go.
- **O2. A made sound keeps no record of its settings.** It is a plain WAV. To change it, make another, or open it in the editor as any sound. _Otherwise:_ the settings are kept beside the sound so the sheet can open on them again. That is a new file in the `.edits` folder or a second version of the recipe, a change to the save path that phase 1 took most care over, and 1.3.0, which is already published, would drop them at its next save of that sound without saying so.
- **O3. Layering is refused.** Phase 1 listed "more than one layer" under _Never_. A second sound is put before or after, not over. _Otherwise:_ a render that adds two sources together, a second version of the recipe, and every edit and the clipboard defined again for two rows.
- **O4. The spoken word is built last and can be dropped by itself.** A rule can already play a sound and then speak the notification. What this adds is a fixed word inside one file, such as a tone and then _database_, which still plays after its voice is removed from the Mac. _Otherwise:_ leave it out, and say on the pages how a rule does a sound and then speech.
- **O5. Nothing of phase 2 can be reached until phase 1 has been used in the app.** Tasks 2 to 4 add code nothing calls. Task 5, which adds the button, waits for the owner's word. _Otherwise:_ both phases reach the app together, and a fault heard in a sound cannot be put down to one of them.

On 2026-12-11, with Task 5 merged and tried through the Accessibility API, the owner said to start Task 7 and chose three things about it, each with the other choice beside it:

- **O6. The parts are a list in the Make a Sound sheet.** The pattern is one part, and a sound or a silence is added before or after it. _Otherwise:_ a fourth button and a sheet of its own.
- **O7. A joined sound holds one pattern at most, the sheet's.** A second pattern is made as a sound first and added as a part. _Otherwise:_ several patterns, each with settings of its own.
- **O8. A macOS sound can be a part, as a sound of yours can.** It is only read. _Otherwise:_ only sounds of yours, as this plan first worded it.

On 2026-12-11, with Task 7 merged and tried through the Accessibility API, the owner said to start Task 8 and chose three things about it, each with the other choice beside it:

- **O9. A word is a part in the list.** **Add Word** is beside **Add Sound** and **Add Silence**, and what was spoken is a row that is moved and removed as any part is. _Otherwise:_ one fixed slot for a word at the end.
- **O10. The voice is chosen from a menu beside the word.** It lists the voices the rule editor lists and starts on the voice the step's alert speaks with, or the Mac's own. _Otherwise:_ no menu, and only the step's voice.
- **O11. A spoken part says 40 characters at most.** A word or a short phrase; a longer line is what a rule's own speech is for. _Otherwise:_ 240 characters, as a rule's spoken line has.

## Rulings

**1. A made sound is a plain file.** The sheet renders samples and installs them as `Name.wav`. It writes no recipe, no source copy and nothing in `.edits`. `SoundRecipe`, `SoundRecipeCodec`, `SoundRender` and `SoundEditStore.save` are not changed, and the recipe's version stays 1. Opened in the editor later, a made sound is a plain sound, as phase 1's Ruling 1 has it for any sound without a recipe.

**2. A make goes through the one install step, and never replaces.** `SoundMaker` stages the WAV under a hidden name, has `SoundImport.check` decode and measure it, and calls `SoundInstall.install` once, with `replacing: false`. A name that is taken, by a sound of yours in any case or by a macOS sound, is refused before anything is written. So a make cannot set a sound aside, and the step that can lose a sound is not reached by it at all.

**3. `rules.json` does not change.** A rule's first alert, its repeat and its last step each already name a sound of their own (`Rule.swift`), so a version of a sound for a later tier is another sound with another name. `RuleSetCodec.currentVersion` stays 6. A field that tied the versions together would make every build before it, 1.3.0 among them, refuse the whole file and run no rule.

**4. Two sounds are never summed.** `SoundRender` writes each frame of its result once, from one source. Putting one sound over another would need a render that adds, a recipe that holds two sources, and the edits, the selection and the clipboard defined for two rows. None of that is needed to make a pattern, a tier's version, a sound after a sound or a word after a tone. Layering stays where phase 1 put it.

**5. Urgency is in the pattern, not the level.** Every sound is brought to the same peak when it plays (phase 1's Ruling 16), so a version that is only louder is the same alert. The more urgent version has a shorter gap, a higher pitch and more pulses, by one fixed step, `moreUrgent`, applied to what the sheet opened on. The sheet has no level control, and says why.

**6. A pulse begins and ends at nothing.** Each pulse starts its wave at zero and is shaped by a rise of 24 ms and a fall of 10 ms, each a raised cosine and each at most a third of the pulse. So no pulse clicks, and a pattern never fails the check for an abrupt start that phase 1 holds an edited sound to. The test sweeps the corners of every range and every preset through `SoundChecks.findings`.

**7. A pattern is always 30 seconds or less.** A choice that would pass it lowers the count, and the sheet says the count it came to. Nothing is refused for length, and nothing over 30 seconds is ever rendered.

**8. The sheet can play before it writes, and a preview still cannot cut off an alert.** It plays through `AlertPlayer.testBuffer`, as the editor does, which is refused while an alert is playing and which a starting alert stops. Phase 1 pinned that one file calls it. The pin is changed, on purpose, to two files, one call each. Without a preview every try would be a file in your sounds folder, which the app cannot remove.

**9. Rendering and making never run on the main actor.** As phase 1's Ruling 6: a detached task over values, each request numbered, and a result that is not the newest dropped.

**10. The pure work is in `NotificationCore`.** The pattern, its arithmetic, its words and what the sheet's controls allow are values and numbers. `SoundMaker` is in `AlertAudio`. The sheet and its model are thin, and held by tests that read their source.

**11. The privacy page lists what a make writes before the code that writes it merges.** It is one staged file, removed at once whatever happens, and one sound.

**12. A join is a new sound, not an edit.** In 2b the parts are decoded, levelled to one peak and put end to end by pure code, and the result is made as any made sound is. There is no undo of it inside the editor, since nothing in the editor changed: the sound it was made from is as it was.

**13. A spoken word is kept as audio, and the word is not kept.** In 2c the word is spoken once into samples, as the player already measures speech, on a synthesizer of its own, refused while an alert plays, and given 15 seconds. The text is written nowhere and logged nowhere. The sound needs no voice afterwards.

## Types

**`NotificationCore`** (pure):

| Type                  | What it is                                                                                                          |
| --------------------- | ------------------------------------------------------------------------------------------------------------------- |
| `PulseDesign`         | Pitch, an optional second pitch, pulse length, gap, count. Its ranges, its clamping, `moreUrgent()` and the presets |
| `PulseDesign.render`  | `-> SampleBuffer`, 48 kHz, both channels the same                                                                   |
| `PulseDesignText`     | Every word the sheet shows or says                                                                                  |
| `PulseDesignControls` | Whether **Play** and **Make** are on, and which findings stop a make                                                |
| `SoundSaveNaming`     | Gains the name suggested for a tier: _Name repeat_, _Name final_, then a number                                     |
| `SoundJoin`           | 2b. Parts put end to end at one peak                                                                                |
| `SoundWord`           | 2c. The limits on a word, and the trim and level of what was spoken                                                 |

**`AlertAudio`**:

| Type                     | What it is                                                                        |
| ------------------------ | --------------------------------------------------------------------------------- |
| `SoundMaker`             | `make(samples, as:)`: check the name, stage, check the audio, install, no sidecar |
| `AlertPlayer.renderWord` | 2c. A word to samples                                                             |

**`SignalLadder`** (thin): `PulseDesignerView`, `PulseDesignerModel`, and the button in `AlertEditorView`.

## On disk

| Path               | What                                                    |
| ------------------ | ------------------------------------------------------- |
| `Name.wav`         | The made sound, 48 kHz stereo float, as a saved edit is |
| `.rendering-….wav` | Staged while making, removed at once whatever happens   |

Nothing else. A file a crash left is removed the next time a sound is added, saved or made, as now.

## The plan

Tasks 2 to 4 are one pull request against `main`, a commit each, since none of them can be reached. Every later task is a pull request of its own. Each is green on both toolchains, with every new test seen to fail once. Nothing new can be reached until Task 5.

### Task 1: this plan

This page, and phase 1's _Not in this plan_ pointed at it.

### Task 2: the pattern, pure

`PulseDesign` and its render. Lengths go to frames once. No file that exists is edited.

- [ ] The length is count × pulse + (count − 1) × gap, to the frame, for a table that has a count of 1 and a gap of 0.
- [ ] Two renders of one pattern are equal, both channels are equal, and the peak is the fixed one.
- [ ] A pulse's first sample is zero, and its zero crossings are those of its pitch. With a second pitch, the pulses alternate.
- [ ] Clamping: not-a-number, the infinities, and a count lowered to keep 30 seconds.
- [ ] Every corner of every range, every preset and four steps of `moreUrgent` from each give no finding but _Too short_, and that one exactly when under half a second.
- [ ] With the rise set to 5 ms the sweep fails, which shows the sweep can fail.

### Task 3: `SoundMaker`

- [ ] In a real temporary folder: a make lists the name, and the file decodes to the samples.
- [ ] A name that is taken, in any case, and a macOS sound's name are refused, and the file that has the name is the same bytes after.
- [ ] A bad name, a silent buffer and one over 30 seconds are refused, and the folder is empty after.
- [ ] A move made to fail leaves no staged file and no sound.
- [ ] A staged file a crash left is removed, and a replace that was stopped is finished first.
- [ ] No `.edits` folder exists after any of these.
- [ ] Read from the source: one call to `install`, with `replacing: false`, and no delete but of the staged file.
- [ ] Every test of `SoundInstall`, `SoundImport` and `SoundEditStore` passes unchanged.
- [ ] The privacy page has the row.

### Task 4: the words and the controls, pure

- [ ] Every word is non-empty and free of code words, by the rule `SoundEditorText` is held to.
- [ ] **Make** is off while a render is running, while the name is refused, while a make is running and for a finding that blocks.
- [ ] The verdict on a name is the one **Save as New** gives, for a table of names.
- [ ] Each way a make can fail has its sentence, by a switch with no default.
- [ ] The name suggested for the repeat and for the last step, and that it is never a macOS sound's and never one that is taken.

### Task 5: the sheet and the button

Waits for O5. **Make a Sound…** beside **Add Sound…** on a rule's first alert, its repeat and its last step. After **Make** the alert it was opened from names the new sound, as a change to the draft, as adding a sound does.

- [ ] Read from the source: the model renders nothing itself, plays through `testBuffer` once and nothing else, and never sets an alert off.
- [ ] The pin on `testBuffer`'s callers names two files, one call each.
- [ ] The render and the make are detached, and a late result is dropped.
- [ ] The button is absent where there is no sound to choose: the panel's tier, and a last step that runs a Shortcut.
- [ ] A make from the repeat changes the repeat's sound and no other.
- [ ] `RuleSetCodec.currentVersion` is 6, and a rule set that names made sounds is written at the version it had.

### Task 6: the pages

`docs/getting-started.md` on making a sound and on a sound for each tier, the changelog, the counts in `docs/architecture.md`, and the human checks below brought up to what was built.

### Task 7: joining, phase 2b

After Task 5 has been tried in the app. `SoundJoin`, a read of a sound of yours for it, and a list of parts in the sheet.

- [ ] Lengths, the level of each part, and the refusals: over 30 seconds, and a part with nothing to hear.
- [ ] A part whose sound is gone or over 30 seconds is refused and nothing is written.
- [ ] Still one call to `install`.

### Task 8: the spoken word, phase 2c

After Task 7, and droppable by itself (O4).

- [x] On made-up samples: the trim, the limits, a word that came out silent, the level.
- [x] Read from the source: no synthesizer in the model, and the text reaches no write and no log.
- [x] With a real voice, where the machine has one, as the tests that speak aloud do.

Built as `SoundWord` (what may be typed, the trim, the level, what is refused), `AlertPlayer.renderWord` (the word spoken once on a synthesizer of its own, refused while an alert plays, given up when one begins, and given 15 seconds), a part `word` in `SoundJoin`, and a row in the sheet with a field, a voice menu and **Add Word**. The trim cuts what is 50 dB or more below the word's own peak from each end and leaves a fiftieth of a second; the level is the peak a pattern is rendered at, raised by at most what a quiet file is. Return in the word's field adds the word, and **Make** is not the default button while that field has the keyboard. The tests with a real voice are in `SpeechSynthesisTests`. The first try in the app, on macOS 27.3, timed out: that macOS never sends the last empty buffer a word's end was read from, and says the utterance is over only through the synthesizer's delegate. A word now ends on either. The player's other speech (an alert's line, a voice's measure, the warm-up) still waits for the empty buffer alone and ends on its 15-second watchdog there; that is older than this task and is not changed by it.

## Human checks

For the owner, on a build with Task 5. No test hears a sound.

On 2026-12-11, on macOS 27.3, in a signed build of the Task 5 branch with `main` merged in (ba7df62), the sheet was driven through the Accessibility API and never seen or heard. From the first alert, the repeat and a last alert, **Play** turned to **Stop** and back by itself when the pattern ran out, and **Make** closed the sheet, left one 48 kHz stereo WAV of the length the sheet gave (`Pulse`, `Pulse repeat`, `Pulse final`), no hidden file and an untouched `.edits`, and set the sound of the step it was opened from and of no other, as a change to the draft, which was then reverted. That is the fifth check below as far as the draft goes, with nothing heard. The rest are still to do.

- [ ] No click at the edge of a pulse, on the Mac's speakers and in headphones, at the shortest pulse and the longest.
- [ ] Two patterns made to differ are told apart from across a room.
- [ ] The version the sheet starts from on tier 3 is heard as more urgent than tier 1's.
- [ ] **Play** in the sheet while an alert escalates is refused, and an alert that starts stops it.
- [ ] A sound made from the repeat is the repeat's sound and the first alert's is unchanged.
- [ ] The name the sheet suggests says the step, `Pulse repeat` and `Pulse final`, and takes the next number when a sound of the name is there.
- [ ] **Make a Sound…** is off while a sound is being added.
- [ ] A made sound plays for its rule after the rules are saved, and after the app is restarted.
- [ ] **Edit Sound…** on a made sound opens it, and offers **Reset to Original** as for any sound.
- [ ] A name that is taken, and a macOS sound's name, change nothing in the sounds folder (`ls -a`).
- [ ] Quit during **Make** leaves no half-made sound and no hidden file.
- [ ] The sheet with the keyboard alone, with VoiceOver, and with **Increase contrast** and **Reduce transparency** on.

For joining (Task 7), on a build with it. On 2026-12-11, in a signed build of the branch (a323a38) and then of `main` (2b73c74), the list was worked through the Accessibility API and never seen or heard: parts were added, moved, stepped and removed, the length shown was the sum of the parts each time, the pattern's controls went off with the pattern removed, **Play** and **Make** went off with only a silence left, and **Make** wrote one WAV in which the pattern and a sound each peaked at -1.94 dBFS with exact silence between them. The checks below are still to do by ear and by eye.

- [ ] A sound of yours after the pattern, and a macOS sound before it, are each heard whole, in order, with no click where two parts meet.
- [ ] A quiet sound beside the pattern is heard at the pattern's level, and the same sound as the only part is as quiet as it was.
- [ ] A silence between two parts is the length the sheet says.
- [ ] Parts that come to more than 30 seconds turn **Play** and **Make** off and the sheet says what they come to.
- [ ] A sound deleted from the folder after it was added as a part is still in what is made, and the sound a part came from is the same bytes afterwards.
- [ ] With the pattern removed, its controls are off and the sheet says why; **Add Pattern** brings it back.
- [ ] Each part's three buttons with the keyboard and with VoiceOver, which says which part each is for.

For the spoken word (Task 8), on a build with it. None of it has been run in the app.

- [ ] A word typed and added is heard in the made sound, whole, with no click at either end and no long pause before it.
- [ ] A word beside the pattern is heard at the pattern's level, with a quiet voice and with a loud one.
- [ ] Return in the word's field adds the word and does not make the sound; Return in the name's field still makes it.
- [ ] **Add Word** while an alert escalates is refused and the sheet says so, and nothing is added.
- [ ] The voice menu starts on the voice the alert speaks with, and on the Mac's own for an alert that does not speak.
- [ ] A sound made with a word still plays the word after the rules are saved and the app is restarted.
- [ ] The log holds no word that was typed (`log show --predicate 'subsystem == "com.jamiewhite.signalladder"'`), and neither does `rules.json`.
- [ ] The word's row, its field and its voice menu with the keyboard alone and with VoiceOver.

## Not in this plan

- **Layering** (Ruling 4), an insert that can be undone inside the editor, and settings kept with a made sound (O2). Each needs the recipe's second version, and is a plan of its own if it is wanted.
- A level control, a sweep of pitch, a drawn envelope, and waveforms other than the one.
- Replacing a sound by making one. A make never replaces.
- **Phase 3**, as phase 1 listed it: change of speed, matching by perceived loudness, hearing a sound as a laptop speaker or an older ear would, a check that two rules' sounds can be told apart, and sound packs.
- Microphone recording, in any phase.

## Risks

| Risk                                             | What holds it                                                                    |
| ------------------------------------------------ | -------------------------------------------------------------------------------- |
| A make loses a sound that pages someone          | Ruling 2: it never replaces, tested with the bytes of the sound whose name it is |
| A pulse clicks                                   | Ruling 6, the sweep in Task 2, and the first human check                         |
| A preview cuts off a page                        | Ruling 8, the pin, and a human check                                             |
| Trial sounds pile up in the folder               | Ruling 8: nothing is written before **Make**                                     |
| An older build meets a made sound                | Rulings 1 and 3: it is a WAV and a name, which every build reads                 |
| The more urgent version is not heard as urgent   | Ruling 5's step is constants in one place, set by ear in the human checks        |
| A spoken word differs from one macOS to the next | Ruling 13: it is spoken once and kept as audio                                   |

## Rollback

Tasks 2 to 4 add files nothing calls, and are removed by reverting them. Task 5 is one button, one sheet and one changed pin. A sound that was made stays a sound: nothing made needs this code to play.
