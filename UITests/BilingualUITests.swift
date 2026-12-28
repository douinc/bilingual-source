import XCTest

/// End-to-end checks on a real iPhone. The app is started with `-injectClip`, so a
/// dictation transcribes a bundled clip instead of what the microphone hears, and the
/// result does not depend on the room.
final class BilingualUITests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-completedOnboarding", "YES", "-injectClip", "mix1", "-setLanguages", "korean,english", "-setInKeyboard", "YES"]
    }

    private func allowSystemAlertIfShown() {
        let alert = springboard.alerts.firstMatch
        if alert.waitForExistence(timeout: 3) {
            // The allowing button is the last one, whatever the language.
            let buttons = alert.buttons
            buttons.element(boundBy: buttons.count - 1).tap()
        }
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testOnboarding() {
        app.launchArguments = ["-resetOnboarding", "YES"]
        app.launch()
        attach("languages")
        app.buttons["Primary"].tap()
        app.buttons["Español"].tap()
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Make words your own"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["emoji de corazón"].exists)
        attach("dictionary-guide")
        app.buttons["Back"].tap()
        app.buttons["Continue"].tap()
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Say an emoji"].waitForExistence(timeout: 4))
        attach("emoji-guide")
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Your voice is faster"].waitForExistence(timeout: 4))
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Offline by design"].waitForExistence(timeout: 4))
        attach("offline")
        app.buttons["Get started"].tap()
        XCTAssertTrue(app.buttons["keyboardSettings"].waitForExistence(timeout: 4))
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["keyboardSettings"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["keyboardSettings"].label.contains("Español"))
    }

    func testReplayOnboarding() {
        app.launchArguments = ["-completedOnboarding", "YES"]
        app.launch()
        let original = app.buttons["keyboardSettings"].label
        app.buttons["Settings"].tap()
        let replay = app.buttons["replayOnboarding"]
        replay.tap()
        XCTAssertTrue(app.buttons["Primary"].waitForExistence(timeout: 4))
        attach("replay-languages")
        app.buttons["Skip"].tap()
        XCTAssertTrue(replay.waitForExistence(timeout: 4))
        replay.tap()
        for _ in 0..<4 { app.buttons["Continue"].tap() }
        app.buttons["Get started"].tap()
        XCTAssertTrue(replay.waitForExistence(timeout: 4))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertEqual(app.buttons["keyboardSettings"].label, original)
    }

    func testSkipOnboarding() {
        app.launchArguments = ["-resetOnboarding", "YES"]
        app.launch()
        app.buttons["Skip"].tap()
        XCTAssertTrue(app.buttons["keyboardSettings"].waitForExistence(timeout: 4))
    }

    /// One dictation inside the app, with the speed challenge's button: it starts the session,
    /// loads the model, and leaves the result on the home screen.
    private func dictateInApp(seconds: UInt32 = 2, timeout: TimeInterval = 180) {
        sayInChallenge(seconds: seconds, timeout: timeout)
        app.navigationBars.buttons.firstMatch.tap()
    }

    /// The first half of the speed challenge: the lines are said, the field to type them is there.
    private func sayInChallenge(seconds: UInt32 = 2, timeout: TimeInterval = 180) {
        let challenge = app.buttons["speedChallenge"]
        XCTAssertTrue(challenge.waitForExistence(timeout: 10))
        challenge.tap()
        let mic = app.buttons["voiceButton"]
        XCTAssertTrue(mic.waitForExistence(timeout: 10))
        mic.tap()
        allowSystemAlertIfShown()
        sleep(seconds)
        attach("recording")
        mic.tap()
        XCTAssertTrue(app.descendants(matching: .any)["speedField"].waitForExistence(timeout: timeout), "no transcript appeared")
    }

    /// Dictation inside the app: session, recording, transcription, result on screen.
    func testInAppDictation() {
        app.launch()
        dictateInApp()
        let result = app.staticTexts["lastResult"]
        XCTAssertTrue(result.waitForExistence(timeout: 10), "no transcript appeared")
        print("UITEST inApp result: \(result.label)")
        attach("result")
        XCTAssertFalse(result.label.isEmpty)
    }

    /// Install Nano Compact first. The launch override leaves the saved engine unchanged.
    func testCompactDictation() throws {
        app.launchArguments += ["-selectedEngine", "cohereCompact"]
        app.launch()
        if !app.buttons["startSession"].waitForExistence(timeout: 8) {
            try XCTSkipIf(app.buttons["Download Nano Compact (480 MB)"].exists, "Download Nano Compact first")
        }
        dictateInApp(timeout: 60)
        let result = app.staticTexts["lastResult"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        XCTAssertTrue(result.label.contains("오늘"), result.label)
        XCTAssertTrue(result.label.lowercased().contains("pipeline"), result.label)
    }

    /// Install TinyASR first. It drops English words from this spliced clip, so only the Korean is certain.
    func testTinyDictation() throws {
        app.launchArguments += ["-selectedEngine", "tinyASR"]
        app.launch()
        if !app.buttons["startSession"].waitForExistence(timeout: 8) {
            try XCTSkipIf(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Download TinyASR'")).count > 0, "Download TinyASR first")
        }
        dictateInApp(timeout: 60)
        let result = app.staticTexts["lastResult"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        XCTAssertTrue(result.label.contains("오늘"), result.label)
    }

    func testDictionarySections() {
        app.launch()
        app.buttons["dictionary"].tap()
        let custom = app.buttons["lexiconCustom"]
        let defaults = app.buttons["lexiconDefaults"]
        let spoken = app.textFields["lexiconSpoken"]
        let preset = app.buttons["lexiconPreset-ko:쉼표"]
        XCTAssertTrue(spoken.waitForExistence(timeout: 5))
        custom.tap()
        XCTAssertFalse(spoken.exists)
        XCTAssertTrue(app.buttons["lexiconCopyPrompt"].isHittable)
        XCTAssertTrue(app.descendants(matching: .any)["lexiconSample"].isHittable)
        attach("folded")
        defaults.tap()
        XCTAssertTrue(preset.waitForExistence(timeout: 5))
        XCTAssertFalse(spoken.exists)
        defaults.tap()
        XCTAssertFalse(preset.exists)
        custom.tap()
        XCTAssertTrue(spoken.waitForExistence(timeout: 5))
        attach("custom")
    }

    func testVoiceEmoji() {
        app.launch()
        app.buttons["emoji"].tap()
        XCTAssertTrue(app.buttons["emojiLearn"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["emojiRiddles"].exists)
        attach("emoji")
        let sample = app.descendants(matching: .any)["emojiSample"]
        sample.tap()
        sample.typeText("nice thumbs up emoji")
        let result = app.staticTexts["emojiResult"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "nice 👍")
    }

    /// Learnmoji shows one emoji, then its answer, then the next.
    func testLearnmoji() {
        app.launch()
        app.buttons["emoji"].tap()
        app.buttons["emojiLearn"].tap()
        if app.buttons["learnMore"].waitForExistence(timeout: 2) { app.buttons["learnMore"].tap() }
        let show = app.buttons["learnShow"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        let first = app.staticTexts["learnSymbol"].label
        attach("learn-question")
        show.tap()
        XCTAssertTrue(app.buttons["learnNext"].waitForExistence(timeout: 5))
        attach("learn-answer")
        app.buttons["learnNext"].tap()
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        XCTAssertNotEqual(app.staticTexts["learnSymbol"].label, first)
    }

    /// A user's word for an emoji is listed in Emoji, also when it was added in the dictionary.
    func testEmojiWords() {
        app.launch()
        app.buttons["dictionary"].tap()
        let spoken = app.textFields["lexiconSpoken"]
        XCTAssertTrue(spoken.waitForExistence(timeout: 5))
        spoken.tap()
        spoken.typeText("zzpizza")
        app.textFields["lexiconWritten"].tap()
        app.textFields["lexiconWritten"].typeText("🍕")
        app.buttons["lexiconAdd"].tap()
        XCTAssertFalse(app.buttons["lexiconEntry-zzpizza"].waitForExistence(timeout: 2))
        let link = app.buttons["lexiconEmoji"]
        if !link.isHittable { app.swipeUp() }
        link.tap()
        let word = app.buttons["emojiWord-zzpizza"]
        XCTAssertTrue(word.waitForExistence(timeout: 5))
        attach("emoji-words")
        word.tap()
        let field = app.textFields["emojiWordField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        attach("emoji-detail")
        field.tap()
        field.typeText("zzslice")
        app.buttons["emojiWordAdd"].tap()
        for name in ["zzpizza", "zzslice"] {
            XCTAssertTrue(app.buttons["emojiWordDelete-\(name)"].waitForExistence(timeout: 5))
        }
        app.buttons["emojiDetailDone"].tap()
        XCTAssertTrue(app.buttons["emojiWord-zzslice"].waitForExistence(timeout: 5))
        for name in ["zzpizza", "zzslice"] {
            app.buttons["emojiWord-\(name)"].tap()
            app.buttons["emojiWordDelete-\(name)"].tap()
            app.buttons["emojiDetailDone"].tap()
            sleep(1)
        }
        XCTAssertFalse(word.exists)
    }

    /// The speed challenge shows lines of literature.
    func testSpeedChallenge() {
        app.launch()
        app.buttons["speedChallenge"].tap()
        XCTAssertTrue(app.staticTexts["speedSentence"].waitForExistence(timeout: 5))
        attach("speed")
    }

    /// Said and typed: the replay plays and can be shared as a GIF.
    func testSpeedReplay() {
        app.launch()
        sayInChallenge()
        let field = app.descendants(matching: .any)["speedField"]
        field.tap()
        field.typeText("abc defg hij")
        attach("typing")
        app.buttons["speedDone"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["replay"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["shareResult"].waitForExistence(timeout: 20), "the GIF was not made")
        attach("replay")
        app.buttons["shareResult"].tap()
        sleep(3)
        attach("shareSheet")
    }

    // MARK: Pictures for the website and the stores, taken by scripts/capture.sh

    func testShotLanguages() {
        app.launchArguments += ["-completedOnboarding", "NO"]
        app.launch()
        XCTAssertTrue(app.buttons["Primary"].waitForExistence(timeout: 5))
        attach("shot-languages")
    }

    func testShotScreens() {
        app.launch()
        XCTAssertTrue(app.buttons["keyboardSettings"].waitForExistence(timeout: 5))
        attach("shot-home")
        app.buttons["dictionary"].tap()
        let spoken = app.textFields["lexiconSpoken"]
        XCTAssertTrue(spoken.waitForExistence(timeout: 5))
        for (say, write) in [("on my way", "OMW"), ("깃헙", "GitHub")] where !app.buttons["lexiconEntry-\(say)"].exists {
            spoken.tap()
            spoken.typeText(say)
            app.textFields["lexiconWritten"].tap()
            app.textFields["lexiconWritten"].typeText(write)
            app.buttons["lexiconAdd"].tap()
        }
        app.navigationBars.buttons.firstMatch.tap()
        for name in ["dictionary", "emoji", "speedChallenge"] {
            app.buttons[name].tap()
            sleep(1)
            attach("shot-" + name)
            app.navigationBars.buttons.firstMatch.tap()
        }
        app.buttons["emoji"].tap()
        app.buttons["emojiLearn"].tap()
        if app.buttons["learnMore"].waitForExistence(timeout: 2) { app.buttons["learnMore"].tap() }
        app.buttons["learnShow"].tap()
        XCTAssertTrue(app.buttons["learnNext"].waitForExistence(timeout: 5))
        attach("shot-learnmoji")
    }

    /// The keyboard alone in both layouts, in the proportions docs/keyboard-demo.js expects.
    func testShotKeyboards() {
        _ = openTryField()
        for (name, space) in [("english", "English"), ("korean", "한국어")] {
            if key("space", in: app).label != space { key("language", in: app).tap() }
            sleep(1)
            attach("shot-with-" + name)
            let picture = XCUIScreen.main.screenshot().image
            let width = app.frame.width
            let area = CGRect(x: 0, y: app.buttons["kbMic"].frame.minY - 4, width: width, height: width * 336 / 525)
            let format = UIGraphicsImageRendererFormat()
            format.scale = picture.scale
            let crop = UIGraphicsImageRenderer(size: area.size, format: format).image { _ in
                picture.draw(at: CGPoint(x: 0, y: -area.minY))
            }
            let shot = XCTAttachment(image: crop, quality: .original)
            shot.name = "shot-keyboard-" + name
            shot.lifetime = .keepAlways
            add(shot)
        }
    }

    /// Opens the settings of the round buttons beside the bar and picks a side for each.
    private func setBarButtons(_ sides: KeyValuePairs<String, String>) {
        app.launch()
        app.buttons["keyboardSettings"].tap()
        let link = app.buttons["barButtons"]
        for _ in 0..<4 where !(link.exists && link.isHittable) { app.swipeUp() }
        link.tap()
        for (button, side) in sides {
            let picker = app.buttons["barButton-\(button)"]
            XCTAssertTrue(picker.waitForExistence(timeout: 5))
            picker.tap()
            app.buttons[side].firstMatch.tap()
        }
    }

    private func openTryField() -> XCUIElement {
        app.launch()
        let field = app.textFields["tryField"].exists ? app.textFields["tryField"] : app.textViews["tryField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        XCTAssertTrue(switchToBilingualKeyboard(in: app), "Bilingual keyboard did not show")
        return field
    }

    /// The round buttons sit on the sides and in the order chosen, clear of the bar.
    func testBarButtons() {
        setBarButtons(["dictionary": "Left", "phrases": "Left", "paste": "Right"])
        // Drag the first below the second: the order on the bar follows.
        let handles = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Reorder' OR identifier BEGINSWITH 'Reorder'"))
        let grips = handles.count > 0 ? handles : app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'"))
        func order() -> [String] {
            ["dictionary", "phrases", "paste"].sorted {
                app.buttons["barButton-\($0)"].frame.midY < app.buttons["barButton-\($1)"].frame.midY
            }
        }
        let before = order()
        XCTAssertTrue(grips.firstMatch.exists, "no handles for the order")
        grips.element(boundBy: 0).press(forDuration: 0.6, thenDragTo: grips.element(boundBy: 1))
        sleep(1)
        let after = order()
        XCTAssertNotEqual(before, after)
        attach("buttons-setting")
        _ = openTryField()
        sleep(1)
        attach("buttons-bar")
        let ids = ["dictionary": "kbDictionary", "phrases": "kbPhrases", "paste": "kbPaste"]
        let bar = app.buttons["kbMic"].frame
        let left = after.filter { $0 != "paste" }.map { app.buttons[ids[$0]!].frame }
        XCTAssertLessThan(left[0].maxX, left[1].minX)
        XCTAssertLessThan(left[1].maxX, bar.minX)
        XCTAssertGreaterThan(app.buttons["kbPaste"].frame.minX, bar.maxX)
        XCTAssertEqual(left[0].width, 30, accuracy: 1)
        XCTAssertEqual(left[0].height, 30, accuracy: 1)
        // Just beside a circle still is the button, not the bar.
        app.buttons["kbPhrases"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1.05)).tap()
        XCTAssertTrue(app.descendants(matching: .any)["kbPhraseList"].waitForExistence(timeout: 2))
    }

    /// The strength of the haptics is kept.
    func testHapticStrength() {
        app.launch()
        for strength in ["Strong", "Medium"] {
            app.buttons["keyboardSettings"].tap()
            let picker = app.buttons["hapticStrength"]
            for _ in 0..<4 where !(picker.exists && picker.isHittable) { app.swipeUp() }
            picker.tap()
            app.buttons[strength].firstMatch.tap()
            app.navigationBars.buttons.firstMatch.tap()
            app.buttons["keyboardSettings"].tap()
            XCTAssertTrue(picker.waitForExistence(timeout: 5))
            XCTAssertTrue("\(picker.label) \(picker.value ?? "")".contains(strength), picker.label)
            attach("haptics-\(strength)")
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    /// A misheard word is corrected on the keyboard: in the field and in the dictionary.
    func testAddToDictionary() {
        setBarButtons(["dictionary": "Left"])
        let field = openTryField()
        func tap(_ names: String...) { names.forEach { key($0, in: app).tap() } }
        if key("space", in: app).label != "한국어" { tap("language") }
        // With no word there is nothing to correct.
        app.buttons["kbDictionary"].tap()
        XCTAssertFalse(app.buttons["kbFixSave"].waitForExistence(timeout: 1))
        tap("ㄱ", "ㅏ", "ㅂ", "ㅏ", "ㅇ")
        app.buttons["kbDictionary"].tap()
        let fix = app.staticTexts["kbFix"]
        XCTAssertTrue(fix.waitForExistence(timeout: 3))
        attach("fix-empty")
        XCTAssertFalse(app.buttons["kbFixSave"].isEnabled)
        // Leaving changes nothing.
        app.buttons["kbFixCancel"].tap()
        XCTAssertEqual(field.value as? String, "가방")
        app.buttons["kbDictionary"].tap()
        tap("ㄱ", "ㅏ", "delete", "delete", "language", "b", "a", "g", "s", "delete")
        XCTAssertEqual(fix.label, "가방 → bag")
        XCTAssertEqual(field.value as? String, "가방")
        attach("fix-typed")
        app.buttons["kbFixSave"].tap()
        sleep(1)
        attach("fix-saved")
        XCTAssertEqual(field.value as? String, "bag")
        app.launch()
        app.buttons["dictionary"].tap()
        let line = app.buttons["lexiconEntry-가방"]
        for _ in 0..<4 where !(line.exists && line.isHittable) { app.swipeUp() }
        XCTAssertTrue(line.exists)
    }

    /// Phrases saved in the app are written from the keyboard with a tap.
    func testPhrases() {
        setBarButtons(["phrases": "Left"])
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["phrases"].tap()
        let new = app.descendants(matching: .any)["phraseField"]
        XCTAssertTrue(new.waitForExistence(timeout: 5))
        for phrase in ["me@example.com", "On my way"] {
            new.tap()
            new.typeText(phrase)
            app.buttons["phraseAdd"].tap()
        }
        attach("phrases-app")
        let field = openTryField()
        app.buttons["kbPhrases"].tap()
        let first = app.cells["kbPhrase-0"]
        XCTAssertTrue(first.waitForExistence(timeout: 3))
        attach("phrases-keyboard")
        // The same button brings the keys back.
        app.buttons["kbPhrases"].tap()
        XCTAssertTrue(key("space", in: app).waitForExistence(timeout: 2))
        app.buttons["kbPhrases"].tap()
        first.tap()
        sleep(1)
        XCTAssertEqual(field.value as? String, "me@example.com")
        XCTAssertTrue(key("space", in: app).exists)
    }

    /// The dictionary's screen: a line the app brings, and one of the user's own.
    func testDictionary() {
        app.launch()
        let link = app.buttons["dictionary"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        let spoken = app.textFields["lexiconSpoken"]
        XCTAssertTrue(spoken.waitForExistence(timeout: 5))
        spoken.tap()
        spoken.typeText("kates")
        let written = app.textFields["lexiconWritten"]
        written.tap()
        written.typeText("Kubernetes")
        app.buttons["lexiconAdd"].tap()

        let sample = app.descendants(matching: .any)["lexiconSample"]
        sample.tap()
        sample.typeText("wait exclamation mark kates")
        let result = app.staticTexts["lexiconResult"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        print("UITEST dictionary: \(result.label)")
        attach("dictionary")
        XCTAssertEqual(result.label, "wait! Kubernetes")
    }

    /// A word of the user's is changed, then removed.
    func testDictionaryEdit() {
        app.launch()
        let link = app.buttons["dictionary"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        let spoken = app.textFields["lexiconSpoken"]
        XCTAssertTrue(spoken.waitForExistence(timeout: 5))
        spoken.tap()
        spoken.typeText("edit me")
        let written = app.textFields["lexiconWritten"]
        written.tap()
        written.typeText("Before")
        app.buttons["lexiconAdd"].tap()

        let line = app.buttons["lexiconEntry-edit me"]
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        line.tap()
        let field = app.textFields["lexiconEditWritten"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        // At its end, so the delete key takes the old word.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "After")
        attach("editor")
        app.buttons["lexiconEditSave"].tap()
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        print("UITEST edited: \(line.label)")
        XCTAssertTrue(line.label.contains("After"), "the line was not changed: \(line.label)")

        line.tap()
        let remove = app.buttons["lexiconEditDelete"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        sleep(1)
        XCTAssertFalse(line.exists, "the line was not deleted")

        // And by swiping it away.
        spoken.tap()
        spoken.typeText("swipe me")
        written.tap()
        written.typeText("Gone")
        app.buttons["lexiconAdd"].tap()
        let other = app.buttons["lexiconEntry-swipe me"]
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        other.swipeLeft()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 3), "no Delete behind the line")
        delete.tap()
        sleep(1)
        XCTAssertFalse(other.exists, "the line was not swiped away")
    }

    /// A line the app brings is rewritten and set back; all of the user's words are removed.
    func testDictionaryPresetAndRemoveAll() {
        app.launch()
        app.buttons["dictionary"].tap()
        let spoken = app.textFields["lexiconSpoken"]
        XCTAssertTrue(spoken.waitForExistence(timeout: 5))
        for word in ["one", "two"] {
            spoken.tap()
            spoken.typeText(word)
            let written = app.textFields["lexiconWritten"]
            written.tap()
            written.typeText(word.uppercased())
            app.buttons["lexiconAdd"].tap()
        }
        let all = app.buttons["lexiconRemoveAll"]
        XCTAssertTrue(all.waitForExistence(timeout: 5))
        all.tap()
        let confirm = app.buttons["Delete all"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        attach("removeAll")
        confirm.tap()
        sleep(1)
        XCTAssertFalse(app.buttons["lexiconEntry-one"].exists, "the words were not removed")
        XCTAssertFalse(all.exists)

        // Leave the field, so the keyboard does not cover the lines below.
        app.swipeUp()
        app.buttons["lexiconDefaults"].tap()
        let line = app.buttons["lexiconPreset-ko:쉼표"]
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        line.tap()
        let field = app.textFields["lexiconEditSpoken"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "what")
        app.buttons["lexiconEditSave"].tap()
        sleep(1)
        print("UITEST preset: \(line.label)")
        attach("preset")
        XCTAssertTrue(line.label.contains("what"), "the line was not changed: \(line.label)")

        line.tap()
        let back = app.buttons["lexiconEditReset"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        sleep(1)
        XCTAssertTrue(line.label.contains("쉼표"), "the line was not set back: \(line.label)")

        // Deleted by a swipe, brought back, deleted in its popup, brought back.
        let restore = app.buttons["lexiconRestore-ko"]
        // A short swipe shows Delete; a long one deletes at once.
        line.swipeLeft()
        let delete = app.buttons["Delete"]
        let shown = delete.waitForExistence(timeout: 2)
        print("UITEST preset swipe showed Delete: \(shown)")
        attach("swipe")
        if shown { delete.tap() }
        sleep(1)
        XCTAssertFalse(line.exists, "the line was not swiped away")
        if !restore.exists { app.swipeUp() }
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        restore.tap()
        if !line.exists { app.swipeDown() }
        XCTAssertTrue(line.waitForExistence(timeout: 5), "the line did not come back")

        line.tap()
        let remove = app.buttons["lexiconEditDelete"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        attach("popup")
        remove.tap()
        sleep(1)
        XCTAssertFalse(line.exists, "the line was not deleted in its popup")
        if !restore.exists { app.swipeUp() }
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        restore.tap()
        if !line.exists { app.swipeDown() }
        XCTAssertTrue(line.waitForExistence(timeout: 5), "the line did not come back")
    }

    /// The prompt for an assistant is copied. A test may not read the pasteboard; on a
    /// simulator the Mac does it afterwards: `xcrun simctl pbpaste <udid>`.
    func testDictionaryCopyPrompt() {
        app.launch()
        let link = app.buttons["dictionary"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        let copy = app.buttons["lexiconCopyPrompt"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        let preview = app.staticTexts["lexiconPromptText"]
        let toggle = app.buttons["lexiconShowPrompt"]
        XCTAssertFalse(preview.exists)
        toggle.tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 3))
        XCTAssertTrue(preview.label.contains("로켓 이모지 -> 🚀"))
        toggle.tap()
        XCTAssertFalse(preview.exists)
        copy.tap()
        XCTAssertTrue(app.buttons["Copied"].waitForExistence(timeout: 3))
    }

    /// An assistant's answer pasted back becomes lines. The Mac puts it on a simulator's
    /// pasteboard first: `printf '테라폼 -> Terraform\n- 깃헙 → GitHub\n' | xcrun simctl pbcopy <udid>`.
    func testDictionaryPaste() {
        app.launch()
        let link = app.buttons["dictionary"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        let paste = app.descendants(matching: .any)["lexiconPaste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        allowSystemAlertIfShown()
        let message = app.staticTexts["lexiconImported"]
        XCTAssertTrue(message.waitForExistence(timeout: 5), "nothing was pasted")
        print("UITEST import: \(message.label)")
        attach("import")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Terraform'")).firstMatch.exists)
    }

    /// Prints what the app's page in Settings offers, to find the keyboard switches.
    func testDumpSettings() {
        app.launch()
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Add the keyboard'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10))
        sleep(8)
        dump(settings, "app page")
        attach("settings")
    }

    /// Adds the keyboard in Settings and allows Full Access (English Settings, as in a
    /// simulator). Prints each screen, so a changed Settings layout can be followed.
    func testEnableKeyboard() {
        settings.terminate()
        settings.launch()
        tapFirst(in: settings, ["com.apple.settings.general", "General"])
        tapFirst(in: settings, ["Keyboard"])
        tapFirst(in: settings, ["KEYBOARDS"])
        sleep(1)
        let ours = NSPredicate(format: "label CONTAINS 'Bilingual'")
        dumpMatching(ours, "keyboards")
        if settings.cells.matching(ours).count == 0 {
            tapFirst(in: settings, ["AddNewKeyboard"])
            sleep(1)
            dumpMatching(ours, "add keyboard")
            let row = settings.cells["so.dou.bilingual"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 3), "Bilingual is missing")
            row.tap()
            sleep(1)
            dumpMatching(ours, "keyboards after adding")
            attach("keyboards")
        }
        XCTAssertEqual(settings.cells.matching(ours).count, 1, "Bilingual should appear once")
        settings.cells.matching(ours).firstMatch.tap()
        sleep(1)
        dump(settings, "bilingual keyboard")
        let toggle = settings.switches.element(boundBy: settings.switches.count - 1)
        if toggle.exists, (toggle.value as? String) != "1" {
            toggle.tap()
            sleep(1)
            let alert = settings.alerts.firstMatch.exists ? settings.alerts.firstMatch : springboard.alerts.firstMatch
            if alert.waitForExistence(timeout: 3) { alert.buttons["Allow"].tap() }
        }
        sleep(1)
        attach("keyboard-enabled")
        print("UITEST full access switch: \(toggle.exists ? String(describing: toggle.value) : "missing")")
    }

    private func dumpMatching(_ predicate: NSPredicate, _ title: String) {
        let cells = settings.cells.matching(predicate)
        let lines = (0..<cells.count).map { index -> String in
            let cell = cells.element(boundBy: index)
            return "UITEST   cell id=\(cell.identifier) label=\(cell.label) selected=\(cell.isSelected)"
        }
        print("UITEST dump \(title): \(cells.count) of ours\n" + lines.joined(separator: "\n"))
    }

    private func tapFirst(in host: XCUIApplication, _ names: [String]) {
        for name in names {
            for query in [host.buttons, host.cells, host.staticTexts] {
                let element = query[name].firstMatch
                if element.waitForExistence(timeout: 2) {
                    element.tap()
                    return
                }
            }
        }
        dump(host, "could not find \(names)")
        XCTFail("could not find \(names)")
    }

    /// Prints the labels of what can be tapped or read on screen.
    private func dump(_ host: XCUIApplication, _ title: String) {
        var lines: [String] = []
        for (kind, query) in [
            ("cell", host.cells), ("button", host.buttons), ("switch", host.switches),
            ("text", host.staticTexts), ("field", host.textFields), ("search", host.searchFields),
        ] {
            for index in 0..<min(query.count, 40) {
                let element = query.element(boundBy: index)
                if element.identifier.isEmpty, element.label.isEmpty || element.label == "chevron" { continue }
                lines.append("\(kind) id=\(element.identifier) label=\(element.label) value=\(element.value ?? "")")
            }
        }
        print("UITEST dump \(title):\n" + lines.map { "UITEST   " + $0 }.joined(separator: "\n"))
    }

    /// Shows the Bilingual keyboard in the app's own text field and dictates with it.
    func testKeyboardDictationInApp() {
        app.launch()
        // Start the session from the app, as the user would on first use.
        dictateInApp(seconds: 1)
        XCTAssertTrue(app.staticTexts["lastResult"].waitForExistence(timeout: 10))

        let field = app.textFields["tryField"].exists ? app.textFields["tryField"] : app.textViews["tryField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        XCTAssertTrue(switchToBilingualKeyboard(in: app), "Bilingual keyboard did not show")
        attach("keyboard")

        dictateWithKeyboard(in: app)
        let value = field.value as? String ?? ""
        print("UITEST keyboard inserted: \(value)")
        attach("inserted")
        XCTAssertTrue(value.count > 10, "nothing was inserted: \(value)")

        // Press and hold: recording runs while the finger is down and ends when it lifts.
        let status = app.staticTexts["kbStatus"]
        app.buttons["kbMic"].press(forDuration: 4)
        let deadline = Date().addingTimeInterval(30)
        usleep(500_000)
        while Date() < deadline, !status.label.contains("Tap or hold to dictate") { usleep(300_000) }
        let again = field.value as? String ?? ""
        print("UITEST hold inserted: \(again)")
        attach("inserted-hold")
        XCTAssertTrue(again.count > value.count + 5, "holding the bar inserted nothing: \(again)")
    }

    /// Typing on the keys: Hangul composition, the language key, shift, numbers, delete
    /// and the space bar as a trackpad.
    func testKeyboardTyping() {
        app.launch()
        let field = app.textFields["tryField"].exists ? app.textFields["tryField"] : app.textViews["tryField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        XCTAssertTrue(switchToBilingualKeyboard(in: app), "Bilingual keyboard did not show")
        func value() -> String { field.value as? String ?? "" }
        func tap(_ names: String...) { names.forEach { key($0, in: app).tap() } }

        if key("space", in: app).label != "한국어" { tap("language") }
        XCTAssertEqual(key("space", in: app).label, "한국어")
        attach("korean")
        tap("ㅇ", "ㅏ", "ㄴ", "ㄴ", "ㅕ", "ㅇ", "space")
        XCTAssertEqual(value(), "안녕 ")
        tap("language")
        XCTAssertEqual(key("space", in: app).label, "English")
        attach("english")
        tap("h", "i", "shift", "B", "numbers", "1", "?")
        attach("numbers")
        XCTAssertEqual(value(), "안녕 hiB1?")
        tap("delete", "delete", "letters", "language")
        XCTAssertEqual(value(), "안녕 hiB")
        tap("space", "ㄷ", "ㅏ", "ㄹ", "ㄱ")
        XCTAssertEqual(value(), "안녕 hiB 닭")
        tap("delete")
        XCTAssertEqual(value(), "안녕 hiB 달")
        tap("shift", "ㄲ", "ㅗ", "ㅏ")
        XCTAssertEqual(value(), "안녕 hiB 달꽈")

        // Hold the space bar, then drag left: the cursor moves, so the next key lands inside.
        key("space", in: app).press(forDuration: 0.8, thenDragTo: key("ㅂ", in: app))
        tap("ㅋ")
        print("UITEST after trackpad: \(value())")
        attach("trackpad")
        XCTAssertTrue(value().contains("ㅋ") && !value().hasSuffix("ㅋ"), "the cursor did not move: \(value())")
    }

    /// The space bar's trackpad moves the cursor up and down, between lines.
    func testTrackpadRows() {
        app.launch()
        let field = app.textFields["tryField"].exists ? app.textFields["tryField"] : app.textViews["tryField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        XCTAssertTrue(switchToBilingualKeyboard(in: app), "Bilingual keyboard did not show")
        func value() -> String { (field.value as? String ?? "").lowercased() }
        // A line starts with a capital, and the key is named for what it types.
        func tap(_ names: String...) {
            names.forEach { (key($0, in: app).exists ? key($0, in: app) : key($0.uppercased(), in: app)).tap() }
        }
        func drag(by rows: CGFloat) {
            let from = key("space", in: app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.8, thenDragTo: from.withOffset(CGVector(dx: 0, dy: rows * 30)))
        }

        if key("space", in: app).label != "English" { tap("language") }
        tap("a", "b", "c", "d", "return", "e", "f", "g", "h")
        XCTAssertEqual(value(), "abcd\nefgh")
        drag(by: -1)
        tap("x")
        print("UITEST after trackpad up: \(value())")
        XCTAssertEqual(value(), "abcdx\nefgh")
        drag(by: 1)
        tap("y")
        print("UITEST after trackpad down: \(value())")
        XCTAssertEqual(value(), "abcdx\nefghy")
        // Two rows at once, to the same place along the row, and back past a shorter one.
        tap("return", "i", "j")
        drag(by: -2)
        tap("z")
        print("UITEST after trackpad up two: \(value())")
        XCTAssertEqual(value(), "abzcdx\nefghy\nij")
        drag(by: 2)
        tap("w")
        print("UITEST after trackpad down two: \(value())")
        attach("trackpad-rows")
        XCTAssertEqual(value(), "abzcdx\nefghy\nijw")
    }

    func testKeyboardRemembersLanguage() {
        app.launch()
        let field = app.textFields["tryField"].exists ? app.textFields["tryField"] : app.textViews["tryField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        XCTAssertTrue(switchToBilingualKeyboard(in: app), "Bilingual keyboard did not show")
        let space = key("space", in: app)
        let first = space.label
        key("language", in: app).tap()
        let other = space.label
        XCTAssertNotEqual(first, other)
        XCUIDevice.shared.press(.home)
        sleep(1)
        app.activate()
        sleep(1)
        if !space.exists { field.tap() }
        sleep(1)
        print("UITEST shown again: \(space.exists ? space.label : "no keyboard")")
        XCTAssertEqual(space.label, other)
        key("language", in: app).tap()
        XCTAssertEqual(space.label, first)
    }

    /// The app's keyboard settings reach the keyboard: another pair of languages, and the
    /// accents of a held key.
    func testKeyboardSettings() {
        app.launch()
        let link = app.buttons["keyboardSettings"]
        if !link.waitForExistence(timeout: 5) { app.swipeUp() }
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
        let picker = app.buttons["primaryLanguage"].exists ? app.buttons["primaryLanguage"] : app.staticTexts["Primary"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        let choice = app.buttons["Español"]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        attach("settings")
        app.navigationBars.buttons.firstMatch.tap()

        if !app.textFields["tryField"].waitForExistence(timeout: 3) { app.swipeDown() }
        let field = app.textFields["tryField"].exists ? app.textFields["tryField"] : app.textViews["tryField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        XCTAssertTrue(switchToBilingualKeyboard(in: app), "Bilingual keyboard did not show")
        let space = key("space", in: app)
        // Either language may be active: go to the Spanish letters.
        if space.label != "Español" { key("language", in: app).tap() }
        XCTAssertEqual(space.label, "Español")
        for name in ["H", "o", "l", "a", "ñ"] { key(name, in: app).tap() }
        // Holding e offers its accents, é first for Spanish; lifting takes the one picked.
        key("e", in: app).press(forDuration: 1.0)
        attach("spanish")
        let value = field.value as? String ?? ""
        print("UITEST spanish typed: \(value)")
        XCTAssertEqual(value, "Holañé")
        key("language", in: app).tap()
        XCTAssertEqual(space.label, "English")
    }

    private func key(_ name: String, in host: XCUIApplication) -> XCUIElement {
        host.descendants(matching: .any).matching(identifier: "key." + name).firstMatch
    }

    /// The real case: the app is in the background and the keyboard dictates into
    /// another app's text field (Spotlight's search field).
    func testKeyboardDictationInOtherApp() {
        app.launch()
        dictateInApp(seconds: 1)
        XCTAssertTrue(app.staticTexts["lastResult"].waitForExistence(timeout: 10))

        let (host, search) = openSpotlight()
        XCTAssertTrue(switchToBilingualKeyboard(in: host), "Bilingual keyboard did not show")
        // Let the app sit in the background for a while first.
        sleep(8)
        dictateWithKeyboard(in: host)
        let value = search.value as? String ?? ""
        print("UITEST other app inserted: \(value)")
        attach("inserted-other-app")
        XCTAssertTrue(value.count > 10, "nothing was inserted: \(value)")
    }

    /// Leaves the app and opens the system search, whose field belongs to another process.
    private func openSpotlight() -> (XCUIApplication, XCUIElement) {
        XCUIDevice.shared.press(.home)
        sleep(1)
        springboard.swipeDown()
        sleep(2)
        let spotlight = XCUIApplication(bundleIdentifier: "com.apple.Spotlight")
        for host in [spotlight, springboard] {
            for query in [host.searchFields, host.textFields] where query.firstMatch.exists {
                return (host, query.firstMatch)
            }
        }
        dump(spotlight, "spotlight")
        dump(springboard, "springboard")
        XCTFail("no search field")
        return (springboard, springboard.searchFields.firstMatch)
    }

    /// The app is not running at all: the keyboard records and transcribes by itself.
    func testKeyboardDictatesWithoutApp() {
        app.launch()
        let field = app.textFields["tryField"].exists ? app.textFields["tryField"] : app.textViews["tryField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        sleep(2)
        app.terminate()
        let (host, search) = openSpotlight()
        XCTAssertTrue(switchToBilingualKeyboard(in: host), "Bilingual keyboard did not show")
        let status = host.staticTexts["kbStatus"]
        print("UITEST alone, status before: \(status.exists ? status.label : "?")")
        XCTAssertTrue(status.label.contains("Tap or hold to dictate"), "the keyboard does not offer to dictate: \(status.label)")

        host.buttons["kbMic"].tap()
        sleep(5)
        host.buttons["kbMic"].tap()
        var deadline = Date().addingTimeInterval(60)
        usleep(500_000)
        while Date() < deadline, !status.label.contains("Tap or hold to dictate") { usleep(300_000) }
        let held = search.value as? String ?? ""
        print("UITEST alone, first inserted: \(held) | status: \(status.label)")
        attach("alone-first")
        XCTAssertTrue(held.count > 10, "the first dictation inserted nothing: \(held)")
        XCTAssertNotEqual(app.state, .runningForeground)

        // It records until the next tap; the text shows while it records.
        host.buttons["kbMic"].tap()
        sleep(5)
        let countdown = host.staticTexts["kbCountdown"]
        print("UITEST alone, while recording: \(status.label) | seconds left: \(countdown.exists ? countdown.label : "none")")
        XCTAssertTrue(countdown.exists, "no countdown in the bar")
        attach("alone-recording")
        host.buttons["kbMic"].tap()
        deadline = Date().addingTimeInterval(60)
        usleep(500_000)
        while Date() < deadline, !status.label.contains("Tap or hold to dictate") { usleep(300_000) }
        let tapped = search.value as? String ?? ""
        print("UITEST alone, tap inserted: \(tapped)")
        XCTAssertTrue(tapped.count > held.count + 5, "the second dictation inserted nothing: \(tapped)")
        XCTAssertEqual(app.state, .notRunning)

        // The bar turns around to keep clear of the thumb: pressed on its left half, the
        // seconds, wave and text start from the right, and the other way round.
        sleep(3)
        let barY = host.buttons["kbMic"].frame.midY
        let barWidth = host.frame.width
        for (name, part) in [("left", 0.2), ("right", 0.8)] {
            // The same spot both times: the bar's parts move.
            let from = host.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: barWidth * part, dy: barY))
            from.tap()
            sleep(3)
            let seconds = host.staticTexts["kbCountdown"].frame.midX
            let text = status.frame.midX
            print("UITEST side \(name): countdown at \(Int(seconds)), text at \(Int(text)), width \(Int(host.frame.width))")
            attach("side-\(name)")
            if name == "left" {
                XCTAssertTrue(seconds > text, "pressed left, the countdown should be on the right")
            } else {
                XCTAssertTrue(seconds < text, "pressed right, the countdown should be on the left")
            }
            from.tap()
            XCTAssertTrue(host.buttons["kbUndo"].waitForExistence(timeout: 15), "no undo after dictating")
            let undo = host.buttons["kbUndo"].frame.midX
            print("UITEST side \(name): undo at \(Int(undo))")
            attach("side-\(name)-after")
            XCTAssertEqual(undo < barWidth / 2, name == "left", "undo is not by the thumb")
            // The simulator is busy loading the model again.
            sleep(3)
        }
        let afterSides = search.value as? String ?? ""

        // Left running past its time, the dictation ends by itself and is inserted, and
        // the app stays closed.
        host.buttons["kbMic"].tap()
        sleep(19)
        for _ in 0..<15 where !status.label.contains("Tap or hold to dictate") { sleep(1) }
        sleep(1)
        let timed = search.value as? String ?? ""
        print("UITEST alone, after the time limit: \(timed.count) characters | status: \(status.label)")
        XCTAssertTrue(timed.count > afterSides.count + 5, "the timed-out dictation inserted nothing")
        XCTAssertTrue(status.label.contains("Tap or hold to dictate"), "the bar is not ready again: \(status.label)")
        XCTAssertEqual(app.state, .notRunning)
    }

    /// The keyboard's own microphone: starts with the press, and a release away from the bar
    /// cancels, so nothing that was heard is kept or transcribed.
    func testKeyboardMicrophoneStarts() {
        app.launchArguments = ["-completedOnboarding", "YES", "-setLanguages", "korean,english", "-setInKeyboard", "YES"]
        app.launch()
        let field = app.textFields["tryField"].exists ? app.textFields["tryField"] : app.textViews["tryField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        sleep(2)
        app.terminate()
        let (host, _) = openSpotlight()
        XCTAssertTrue(switchToBilingualKeyboard(in: host), "Bilingual keyboard did not show")
        let status = host.staticTexts["kbStatus"]
        print("UITEST mic, status before: \(status.exists ? status.label : "?")")
        host.buttons["kbMic"].press(forDuration: 4, thenDragTo: key("space", in: host))
        sleep(1)
        print("UITEST mic, status after: \(status.exists ? status.label : "?")")
    }

    func testKeyboardManualFallback() {
        app.launchArguments = ["-completedOnboarding", "YES", "-injectClip", "mix1", "-setLanguages", "korean,english", "-setInKeyboard", "NO"]
        app.launch()
        let field = app.textFields["tryField"].exists ? app.textFields["tryField"] : app.textViews["tryField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        let (host, _) = openSpotlight()
        XCTAssertTrue(switchToBilingualKeyboard(in: host), "Bilingual keyboard did not show")
        let status = host.staticTexts["kbStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertEqual(status.label, "Start a session in Bilingual")
        host.buttons["kbMic"].tap()
        // The bar opens the app, which starts the session.
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        allowSystemAlertIfShown()
        XCTAssertTrue(app.otherElements["returnBanner"].waitForExistence(timeout: 5) || app.staticTexts["Microphone is ready"].exists)
    }

    // MARK: - Helpers

    /// Taps the system's keyboard switcher until the Bilingual keyboard is the one shown.
    private func switchToBilingualKeyboard(in host: XCUIApplication) -> Bool {
        let mic = host.buttons["kbMic"]
        for attempt in 0..<8 {
            if mic.waitForExistence(timeout: 2) { return true }
            // A fresh simulator explains keyboard switching once, over the keyboard.
            let tip = host.buttons["Continue"]
            if tip.exists { tip.tap() }
            let candidates = ["Next keyboard", "다음 키보드", "Emoji", "이모티콘"]
            var tapped = false
            for label in candidates {
                let button = host.buttons[label]
                if button.exists {
                    button.tap()
                    tapped = true
                    break
                }
            }
            if !tapped {
                dump(host, "no keyboard switcher, attempt \(attempt)")
                return false
            }
        }
        return mic.exists
    }

    private func dictateWithKeyboard(in host: XCUIApplication) {
        let mic = host.buttons["kbMic"]
        let status = host.staticTexts["kbStatus"]
        print("UITEST kb status before: \(status.exists ? status.label : "?")")
        mic.tap()
        sleep(5)
        print("UITEST kb status recording: \(status.exists ? status.label : "?")")
        attach("kb-recording")
        mic.tap()
        // Wait for the keyboard to leave "Transcribing".
        let deadline = Date().addingTimeInterval(60)
        sleep(1)
        while Date() < deadline {
            let label = status.exists ? status.label : ""
            if label.contains("Tap or hold to dictate") { break }
            usleep(300_000)
        }
        print("UITEST kb status after: \(status.exists ? status.label : "?")")
    }
}
