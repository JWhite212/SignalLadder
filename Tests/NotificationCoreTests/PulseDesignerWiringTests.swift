import XCTest
@testable import NotificationCore

/// What has to hold of the sheet that makes a sound, and of the button that opens it, read as text, since the app target
/// has no tests and a line that sets an alert off, plays a sound the wrong way or says a word of its own builds cleanly
/// (sound editor phase 2 plan, Task 5). The decisions are the core's and are tested there (`PulseDesignerStateTests`,
/// `PulseDesignRenderingTests`, `PulseDesignControlsTests`, `PulseDesignTextTests` and `MadeSoundNamingTests`). These hold
/// that the files hand on to them and to the player as they should: the model renders nothing itself, plays only a
/// preview, never sets an alert off, makes in a detached task and takes only the newest result; the button is where Add
/// Sound… is and nowhere else; and a make names the sound for the step it was opened from. They start nothing and show no
/// window.
final class PulseDesignerWiringTests: XCTestCase {
    private func model() throws -> String { try code("PulseDesignerModel.swift") }
    private func view() throws -> String { try code("PulseDesignerView.swift") }
    private func editor() throws -> String { try code("AlertEditorView.swift") }
    private func ruleModel() throws -> String { try code("RuleEditorModel.swift") }

    /// Everything that is called on or read from the player held, as written after `player.`.
    private func playerCalls(in source: String) -> [String] {
        var found: [String] = []
        var from = source.startIndex
        while let range = source.range(of: "player.", range: from..<source.endIndex) {
            from = range.upperBound
            if let before = source[..<range.lowerBound].last, before.isLetter || before.isNumber || before == "_" { continue }
            found.append(String(source[range.upperBound...].prefix { $0.isLetter || $0.isNumber || $0 == "_" }))
        }
        return found
    }

    /// The names of the player's public methods, read from its source, so that a method added to it is one the model is
    /// held from too.
    private func methodsOfThePlayer() throws -> [String] {
        let player = try packageCode("Sources/AlertAudio/AlertPlayer.swift")
        var names: [String] = []
        for line in player.components(separatedBy: "\n") {
            let text = line.trimmingCharacters(in: .whitespaces)
            guard text.hasPrefix("public func ") else { continue }
            names.append(String(text.dropFirst("public func ".count).prefix { $0.isLetter || $0.isNumber || $0 == "_" }))
        }
        return names
    }

    /// The first argument of each call of `name`, as written, where `name` is not the end of a longer name.
    private func firstArguments(of name: String, in code: String) -> [String] {
        var found: [String] = []
        var from = code.startIndex
        while let range = code.range(of: name + "(", range: from..<code.endIndex) {
            from = range.upperBound
            if let before = code[..<range.lowerBound].last, before.isLetter || before.isNumber || before == "_" || before == "." {
                continue
            }
            var depth = 0
            var argument = ""
            scan: for character in code[range.upperBound...] {
                switch character {
                case "(", "[", "{": depth += 1
                case ")", "]", "}":
                    if depth == 0 { break scan }
                    depth -= 1
                case ",": if depth == 0 { break scan }
                default: break
                }
                argument.append(character)
            }
            found.append(argument.split(whereSeparator: \.isWhitespace).joined(separator: " "))
        }
        return found
    }

    // MARK: - The files hold no word of their own

    func testTheFilesAreHeldToTheTextEnumsAsEveryNewFileIs() throws {
        XCTAssertTrue(HeldFiles.strictViews.contains("PulseDesignerView.swift"))
        XCTAssertTrue(HeldFiles.baselineOthers.contains { $0.file == "PulseDesignerModel.swift" && $0.literals.isEmpty })
        XCTAssertEqual(LiteralRules.violations(in: try XCTUnwrap(AppSources.read("PulseDesignerView.swift")), policy: .strictView), [])
        XCTAssertEqual(LiteralRules.violations(in: try XCTUnwrap(AppSources.read("PulseDesignerModel.swift")),
                                               policy: .baseline([])), [])
    }

    func testAWordTypedIntoEitherFileIsRefused() throws {
        for (file, anchor, typed, word) in [
            ("PulseDesignerView.swift", "Text(PulseDesignText.title)", #"Text("Make a Sound")"#, "Make a Sound"),
            ("PulseDesignerView.swift", "Button(PulseDesignText.moreUrgent)", #"Button("More urgent")"#, "More urgent"),
            ("PulseDesignerModel.swift", "say(PulseDesignText.previewFailed)", #"say("It did not play")"#, "It did not play"),
        ] {
            let source = try XCTUnwrap(AppSources.read(file), file)
            XCTAssertTrue(source.contains(anchor), "\(anchor) is where this test types a word")
            let policy: LiteralPolicy = file.hasSuffix("View.swift") ? .strictView : .baseline([])
            XCTAssertEqual(LiteralRules.violations(in: source.replacingOccurrences(of: anchor, with: typed), policy: policy).map(\.text),
                           [word], "\(file): \(word)")
        }
    }

    func testEveryTextLabelAndButtonOfTheViewTakesItsWordsFromTheTextEnumsOrFromWordsTheModelHolds() throws {
        let allowed = ["PulseDesignText.", "EditorText.", "SoundEditorText."]
        let fromTheModel: Set<String> = ["message", "note", "sentence", "label", "said", "model.message"]
        let chosenByState = ["model.isPlaying ? PulseDesignText.", "model.isMaking ? PulseDesignText."]
        var seen = 0
        let source = try view()
        for name in ["Text", "Label", "Toggle", "Button", "Menu", "Stepper", "TextField"] {
            for argument in firstArguments(of: name, in: source) where !argument.isEmpty {
                seen += 1
                if argument.hasPrefix("{") { continue }
                XCTAssertTrue(allowed.contains { argument.hasPrefix($0) } || fromTheModel.contains(argument)
                                || chosenByState.contains { argument.hasPrefix($0) },
                              "\(name)(\(argument) … is not from PulseDesignText or the editors' texts")
            }
        }
        XCTAssertGreaterThan(seen, 10, "the scan finds the calls it is meant to hold")
        XCTAssertTrue(source.contains("Label(model.isPlaying ? PulseDesignText.stop : PulseDesignText.play,"))
        XCTAssertTrue(source.contains("Button(model.isMaking ? PulseDesignText.making : PulseDesignText.make) { make() }"))
    }

    // MARK: - The model renders nothing itself, and plays only a preview

    func testTheModelHoldsNoRenderArithmeticAndBuildsNoSamples() throws {
        let model = try model()
        for work in ["sin(", "cos(", "SampleBuffer(", "SampleBuffer.", "[Float]", ".render()", "Loudness.", "SoundChecks.",
                     "SoundRender.", "AVAudio", "pow(", ".pi"] {
            XCTAssertEqual(count(work, in: model), 0, "\(work) is not the model's to do")
        }
        XCTAssertEqual(count("PulseDesignRendering.render(", in: model), 1, "the one render, which is `PulseDesign.render()` over values")
        XCTAssertEqual(count("PulseDesign(", in: model), 0, "a pattern is never built here: the state holds it")
    }

    func testTheModelPlaysThroughTestBufferOnceAtTheGainTheRenderWasGivenAndThroughThePlanTheEditorUses() throws {
        let model = try model()
        XCTAssertEqual(count("testBuffer(", in: model), 1)
        XCTAssertEqual(count("try player.testBuffer(rendered.samples, gainDB: gain, from: plan.start, loop: plan.loop)", in: model), 1)
        let play = try body(of: "private func play() {", in: model)
        let call = try position(of: "player.testBuffer(", in: play)
        XCTAssertLessThan(try position(of: "guard controls.canPlay, let rendered else { return }", in: play), call,
                          "only when the controls say there is something to hear and no render is under way")
        XCTAssertLessThan(try position(of: "guard let gain = rendered.previewGainDB else {", in: play), call)
        XCTAssertLessThan(try position(of: "SoundPreviewPlan.make(", in: play), call)
        XCTAssertEqual(count(".peak", in: model) + count("peak(", in: model), 0,
                       "the gain is worked out once, with the render, from all of the pattern")
    }

    func testAPreviewThatDidNotPlayIsToldAnAlertIsSoundingOnlyWhenOneIsAndOtherwiseThatItCouldNotPlay() throws {
        let play = try body(of: "private func play() {", in: try model())
        XCTAssertLessThan(try position(of: "} catch AlertPlayer.Failure.alertPlaying {", in: play),
                          try position(of: "say(PulseDesignText.previewRefused)", in: play))
        XCTAssertLessThan(try position(of: "say(PulseDesignText.previewRefused)", in: play), try position(of: "} catch {", in: play))
        XCTAssertLessThan(try position(of: "} catch {", in: play), try position(of: "say(PulseDesignText.previewFailed)", in: play))
    }

    func testTheModelNamesNoMethodOfThePlayerButTheTestBufferAndTheStopOfAPreviewAndNeverSetsAnAlertOff() throws {
        let model = try model()
        let calls = playerCalls(in: model)
        XCTAssertEqual(Set(calls), ["testBuffer", "stopTest", "previewFrame", "renderWord"])
        XCTAssertEqual(calls.filter { $0 == "renderWord" }.count, 1, "a word is spoken once, by the player (Task 8)")
        XCTAssertEqual(calls.filter { $0 == "testBuffer" }.count, 1)
        XCTAssertEqual(calls.filter { $0 == "stopTest" }.count, 2, "Stop, and the sheet going away")
        let methods = try methodsOfThePlayer()
        for known in ["play", "testBuffer", "testSound", "silence", "speak", "playAndSpeak", "forgetPreparedSounds", "stopTest"] {
            XCTAssertTrue(methods.contains(known), "the scan of the player's methods finds \(known)")
        }
        for name in methods where !["testBuffer", "stopTest"].contains(name) {
            if name != "renderWord" {
                XCTAssertEqual(count(".\(name)(", in: model), 0, "the model never calls the player's \(name)")
            }
            XCTAssertEqual(count("\(name)(", in: try view()), 0, "the view never calls the player's \(name)")
        }
        for file in ["PulseDesignerModel.swift", "PulseDesignerView.swift"] {
            let source = try code(file)
            for word in ["forgetPreparedSounds", "alertSetOff", "isPlayingAlert", "playAndSpeak", "outcome(of", "prepareSpeech", "silence()"] {
                XCTAssertEqual(count(word, in: source), 0, "\(file) names \(word)")
            }
        }
        XCTAssertEqual(count("AlertPlayer", in: try view()), 0, "the view never touches the player")
    }

    func testAChangeToThePatternStopsAPreviewThatIsPlayingAndTheSheetGoingAwayStopsOneOfItsOwn() throws {
        let model = try model()
        XCTAssertTrue(try body(of: "private func changed() {", in: model).contains("if isPlaying { stop() }"))
        let edit = try body(of: "private func edit(_ change: (inout PulseDesignerState) -> Void) {", in: model)
        XCTAssertLessThan(try position(of: "guard state.design != before else { return }", in: edit), try position(of: "changed()", in: edit))
        let closed = try body(of: "func sheetClosed() {", in: model)
        XCTAssertTrue(closed.contains("if isPlaying { player.stopTest() }"))
        XCTAssertTrue(closed.contains("renderTickets.cancelAll()"))
        XCTAssertTrue(closed.contains("makeTickets.cancelAll()"))
        XCTAssertTrue(try view().contains(".onDisappear { model.sheetClosed() }"), "whichever way the sheet goes away")
        XCTAssertTrue(try body(of: "func stop() {", in: model).contains("player.stopTest()"))
        XCTAssertTrue(try body(of: "private func follow() -> Bool {", in: model).contains("if player.previewFrame != nil { return true }"),
                      "the end of a preview is found by the player saying it has none")
        XCTAssertEqual(count("Timer", in: model), 0, "no run loop timer: a task that is cancelled with the preview")
    }

    func testTheViewDoesNoWorkOfItsOwn() throws {
        let view = try view()
        for call in ["SoundMaker", "SoundLibrary", "Task.detached", "FileManager", "SoundInstall", "PulseDesign(", "PulseDesignRendering"] {
            XCTAssertEqual(count(call, in: view), 0, "the view does not do \(call)")
        }
        XCTAssertEqual(count("Task {", in: view), 1, "the one task a make is begun in, which closes the sheet when it was made")
        XCTAssertTrue(try body(of: "private func make() {", in: view).contains("Task { if await model.make() { dismiss() } }"))
    }

    // MARK: - Nothing slow runs on the main actor

    func testARenderAndAMakeAreInDetachedTasksAndTheModelIsOnlyHandedValues() throws {
        let model = try model()
        XCTAssertEqual(count("Task.detached(", in: model), 4, "the listing of the names, a render, a make and the read of a sound that is to be a part")
        for (call, request) in [("PulseDesignRendering.render(", "private func requestRender() {"),
                                ("SoundPartReader(library: library).read(", "func addSound(_ name: String) {"),
                                ("SoundMaker(library: library).make(", "func make() async -> Bool {")] {
            XCTAssertEqual(count(call, in: model), 1, call)
            let asked = try body(of: request, in: model)
            let detached = try position(of: "await Task.detached(priority: .userInitiated) {", in: asked)
            XCTAssertLessThan(detached, try position(of: call, in: asked), "\(call) is inside the detached task")
            XCTAssertLessThan(try position(of: call, in: asked), try position(of: "}.value", in: asked))
        }
        XCTAssertEqual(count("SoundMaker(", in: model), 1)
        XCTAssertEqual(count(".make(samples:", in: model), 1, "the one make, and it is `SoundMaker`'s")
    }

    func testARenderAndAMakeEachCompareTheirRequestNumberBeforeTheirResultIsApplied() throws {
        let model = try model()
        let render = try body(of: "private func requestRender() {", in: model)
        XCTAssertTrue(render.contains("let number = renderTickets.request()"))
        XCTAssertTrue(render.contains("self?.takeRender(made, of: parts, askedFor: number)"))
        let take = try body(of: "private func takeRender(_ made: PulseJoinResult, of parts: SoundJoinParts, askedFor number: Int) {", in: model)
        XCTAssertTrue(take.contains("guard !isClosed, renderTickets.accept(number) else { return }"))
        XCTAssertLessThan(try position(of: "renderTickets.accept(number)", in: take), try position(of: "rendered = sound", in: take),
                          "checked against the newest request before it is swapped in")

        let make = try body(of: "func make() async -> Bool {", in: model)
        XCTAssertTrue(make.contains("guard !isClosed, makeTickets.accept(number) else { return false }"))
        XCTAssertLessThan(try position(of: "let number = makeTickets.request()", in: make), try position(of: "await Task.detached(", in: make))
        XCTAssertLessThan(try position(of: "}.value", in: make), try position(of: "makeTickets.accept(number)", in: make))
        XCTAssertLessThan(try position(of: "makeTickets.accept(number)", in: make), try position(of: "isMaking = false", in: make))
        XCTAssertLessThan(try position(of: "makeTickets.accept(number)", in: make), try position(of: "onMade(given)", in: make),
                          "a result that is late is dropped and names nothing")
        XCTAssertEqual(count("renderTickets.accept(", in: model), 1)
        XCTAssertEqual(count("makeTickets.accept(", in: model), 1)
    }

    func testAMakeIsBegunOnlyUnderTheNameTheControlsAllowAndReportsFailureInTheTextsWords() throws {
        let source = try model()
        let make = try body(of: "func make() async -> Bool {", in: source)
        XCTAssertTrue(make.contains("guard let name = controls.nameToMake, let samples = rendered?.samples else { return false }"))
        XCTAssertLessThan(try position(of: "guard let name = controls.nameToMake", in: make), try position(of: "isMaking = true", in: make))
        XCTAssertTrue(make.contains("make(samples: samples, as: name)"), "under that name and no other")
        XCTAssertTrue(make.contains("say(PulseDesignText.makeFailure(failure))"))
        XCTAssertEqual(count("makeFailure(", in: source), 1)
        XCTAssertEqual(count("replacing", in: source), 0, "a make never replaces, and nothing here says otherwise")
        XCTAssertEqual(count("description", in: source), 0, "no failure's own description is shown")
        XCTAssertEqual(count("localizedDescription", in: source), 0)
    }

    func testSuccessTellsTheAlertAndClosesTheSheetAndFailureLeavesItOpen() throws {
        let make = try body(of: "func make() async -> Bool {", in: try model())
        let success = try position(of: "case .success(let given):", in: make)
        let failure = try position(of: "case .failure(let failure):", in: make)
        XCTAssertLessThan(success, failure)
        XCTAssertTrue(String(make[success..<failure]).contains("onMade(given)"))
        XCTAssertTrue(String(make[success..<failure]).contains("return true"))
        XCTAssertTrue(String(make[failure...]).contains("return false"))
        XCTAssertFalse(String(make[failure...]).contains("onMade("))
        XCTAssertEqual(count("onMade(", in: try model()), 1)
        let view = try view()
        XCTAssertTrue(view.contains(".interactiveDismissDisabled(model.isMaking)"), "no closing over a make that is under way")
        XCTAssertTrue(view.contains(".keyboardShortcut(.cancelAction)"))
        XCTAssertTrue(view.contains(".keyboardShortcut(wordHasFocus && !model.typedWord.isEmpty ? nil : .defaultAction)"),
                      "Return makes the sound, but for while a word is being typed, when it adds the word")
        XCTAssertTrue(view.contains(".disabled(!controls.canMake)"))
        XCTAssertTrue(view.contains(".disabled(!controls.canPlay)"))
        XCTAssertTrue(view.contains(".disabled(model.isMaking)"), "Cancel waits for a make")
        XCTAssertEqual(count(".onSubmit { make() }", in: view), 1, "Return in the name field makes the sound, as it does in the editor")
    }

    // MARK: - The button

    func testTheButtonIsBesideAddSoundInTheSameBodyAndUnderTheSameCondition() throws {
        let view = try editor()
        let controls = try body(of: "private func soundControls(name: String) -> some View {", in: view)
        XCTAssertEqual(count("Button(PulseDesignText.makeSoundButton) { makeSound() }", in: view), 1)
        let add = try position(of: "Button(model.isAddingSound ? EditorText.addingSound : EditorText.addSound) { chooseSound() }", in: controls)
        let make = try position(of: "Button(PulseDesignText.makeSoundButton) { makeSound() }", in: controls)
        let edit = try position(of: "Button(EditorText.editSound) { editSound(name) }", in: controls)
        XCTAssertLessThan(add, make)
        XCTAssertLessThan(make, edit, "in the row of Add Sound…, Edit Sound… and Show Sounds Folder")
        // Only where the alert plays a sound: the one condition Add Sound… is shown under.
        XCTAssertEqual(count("soundControls(name:", in: view), 2, "its definition and its one use")
        let shown = try body(of: "var body: some View {", in: view)
        XCTAssertTrue(shown.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .contains("if let name = action?.soundName { soundControls(name: name)"))
        XCTAssertEqual(count("makeSound()", in: view), 2, "the button and the function, so no other way in")
    }

    func testASoundIsNotMadeWhileOneIsBeingAddedSinceEachNamesTheAlertsSoundWhenItIsDone() throws {
        let controls = try body(of: "private func soundControls(name: String) -> some View {", in: try editor())
        XCTAssertTrue(controls.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .contains("Button(PulseDesignText.makeSoundButton) { makeSound() } .disabled(model.isAddingSound)"))
    }

    func testANameThatWasNotTypedIsSuggestedAgainOnceAMakeHasListedTheSoundsAgain() throws {
        let make = try body(of: "func make() async -> Bool {", in: try model())
        let listed = try position(of: "macOSSounds = made.macOS", in: make)
        let suggested = try position(of: "state.refreshSuggestion(ownSounds: made.own, macOSSounds: made.macOS)", in: make)
        XCTAssertLessThan(listed, suggested)
        XCTAssertLessThan(suggested, try position(of: "switch made.result {", in: make), "whether it was made or not")
    }

    func testTheButtonIsAbsentWhereThereIsNoSoundToChooseWhichIsThePanelsTierAndALastStepThatRunsAShortcut() throws {
        let ladder = try code("LadderEditorView.swift")
        XCTAssertEqual(count("AlertEditorView(", in: ladder), 3, "tier 1, the repeat and the last step, and no other")
        let tier2 = try body(of: "private var tier2: some View {", in: ladder)
        XCTAssertEqual(count("AlertEditorView(", in: tier2), 0, "the panel's tier has no alert editor, so no Add Sound… and no Make a Sound…")
        let tier4 = try body(of: "private var tier4: some View {", in: ladder)
        let shortcut = try position(of: "case .shortcut(let name):", in: tier4)
        let alert = try position(of: "case .alert:", in: tier4)
        XCTAssertLessThan(alert, shortcut)
        XCTAssertEqual(count("AlertEditorView(", in: String(tier4[alert..<shortcut])), 1, "under the alert case")
        XCTAssertEqual(count("AlertEditorView(", in: String(tier4[shortcut...])), 0, "and not under the Shortcut case")
        for role in ["role: .first", "role: .repeating", "role: .final"] {
            XCTAssertEqual(count(role, in: ladder), 1, role)
        }
        XCTAssertEqual(count("makeSoundDesigner", in: ladder), 0, "the ladder opens nothing: only the alert editor's own row does")
        XCTAssertEqual(count("makeSoundButton", in: ladder), 0)
    }

    func testTheSheetIsOpenedWithThisAlertsRoleAndGainAndHeldByTheViewThatOpensIt() throws {
        let view = try editor()
        XCTAssertEqual(count("@State private var designer: PulseDesignerModel?", in: view), 1)
        XCTAssertTrue(try body(of: "private func makeSound() {", in: view)
            .contains("designer = model.makeSoundDesigner(for: role, ruleGainDB: soundGain.wrappedValue)"))
        XCTAssertEqual(count(".sheet(item: $designer) { PulseDesignerView(model: $0) }", in: view), 1)
        XCTAssertEqual(count("PulseDesignerView(", in: try ruleModel()), 0)
    }

    // MARK: - A make names the sound for the step it was opened from

    func testAMakeIsHandedToTheRuleEditorWhichNamesTheSoundForThatStepOfThatRuleAndNoOther() throws {
        let model = try ruleModel()
        let open = try body(of: "func makeSoundDesigner(for role: AlertEditing.Role, ruleGainDB: Double) -> PulseDesignerModel? {", in: model)
        XCTAssertTrue(open.contains("guard let id = selection else { return nil }"))
        XCTAssertTrue(open.contains("onMade: { [weak self] name in self?.soundMade(name, for: role, inRule: id) })"))
        XCTAssertTrue(open.contains("library: store.sounds, player: store.player"))
        let made = try body(of: "func soundMade(_ name: String, for role: AlertEditing.Role, inRule id: Rule.ID) {", in: model)
        XCTAssertTrue(made.contains("rules[index] = AlertEditing.naming(made: name, for: role, in: rules[index])"))
        XCTAssertTrue(made.contains("guard let index = rules.firstIndex(where: { $0.id == id }) else { return }"))
        XCTAssertEqual(count("AlertEditing.naming(made:", in: model), 1)
        XCTAssertLessThan(try position(of: "onSoundAdded?(false)", in: made), try position(of: "refreshSounds()", in: made),
                          "as adding a sound that took no sound's place is told")
        XCTAssertLessThan(try position(of: "refreshSounds()", in: made), try position(of: "AlertEditing.naming(made:", in: made),
                          "the sounds are listed again before the alert names the new one")
        XCTAssertEqual(count("forgetPreparedSounds", in: made), 0, "a made sound is new, and not one the player holds")
        XCTAssertEqual(count("onSoundAdded?(", in: made), 1)
    }

    func testAMakeNeverTouchesTheRulesFile() throws {
        for source in [try model(), try view()] {
            XCTAssertEqual(count("RuleSetCodec", in: source), 0)
            XCTAssertEqual(count("RulesFile", in: source), 0)
            XCTAssertEqual(count("store.file", in: source), 0)
        }
        XCTAssertEqual(RuleSetCodec.currentVersion, 6)
    }
}
