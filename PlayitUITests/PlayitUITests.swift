import XCTest

final class PlayitUITests: XCTestCase {
    private var app: XCUIApplication!
    /// The tests find controls by their Simplified Chinese text, whatever
    /// language the Simulator is set to.
    private static let chinese = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-prism-sample-media"] + Self.chinese
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 15))
    }

    func testHiddenSelectionRequiresScopeBeforeDeleting() {
        let first = app.buttons["media.sample-motion.mp4"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        app.buttons["library.select"].tap()
        first.tap()
        XCTAssertFalse(app.buttons["library.import"].exists)
        searchField.tap()
        searchField.typeText("variable")
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: first)
        waitForExpectations(timeout: 8)
        let second = app.buttons["media.sample-variable.mkv"]
        second.tap()
        let review = app.buttons["selection.review"]
        XCTAssertEqual(review.label, "已选 2 项")
        XCTAssertEqual(review.value as? String, "1 项不在当前结果中")
        app.buttons["selection.delete"].tap()
        let visible = app.buttons["selection.visibleOnly"]
        XCTAssertTrue(visible.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["file.confirmDelete"].exists)
        visible.tap()
        XCTAssertTrue(app.buttons["file.confirmDelete"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["删除 1 个文件？"].firstMatch.exists)
        // Never confirm a destructive action in this scope regression test.
    }

    func testImportAndSettingsAreSeparate() {
        app.buttons["library.settings"].tap()
        XCTAssertTrue(app.buttons["library.language"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["library.about"].exists)
        XCTAssertFalse(app.buttons["folder.new"].exists)
    }

    func testDirectStepSizeSelection() {
        openVideo("sample-motion.mp4")
        app.buttons["player.nextFrame"].tap()
        let menu = app.buttons["player.frameStepSize"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        app.buttons["约 10 帧"].firstMatch.tap()
        XCTAssertEqual(menu.value as? String, "约 10 帧")
        menu.tap()
        app.buttons["1 帧"].firstMatch.tap()
        XCTAssertEqual(menu.value as? String, "1 帧")
    }

    func testGlobalMediaFiltersAndSearch() {
        app.buttons["所有图片"].tap()
        XCTAssertTrue(app.buttons["media.sample-still.png"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["media.sample-motion.mp4"].exists)
        app.buttons["所有视频"].tap()
        let search = searchField
        search.tap()
        search.typeText("sample-variable")
        XCTAssertTrue(app.buttons["media.sample-variable.mkv"].waitForExistence(timeout: 5))
        let absent = NSPredicate(format: "exists == false")
        expectation(for: absent, evaluatedWith: app.buttons["media.sample-motion.mp4"])
        waitForExpectations(timeout: 5)
    }

    /// AVFoundation cannot open Matroska or AVI, so their durations come from the
    /// libmpv probe. A probe that fails to start leaves "-:--" in these rows.
    func testMatroskaAndAVIRowsShowDurations() {
        app.buttons["所有视频"].tap()
        for (filename, duration) in [("sample-variable.mkv", "0:01"), ("sample-legacy.avi", "0:02")] {
            // Another test may have left a moved copy of the sample in a folder.
            let row = app.buttons.matching(identifier: "media.\(filename)").firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), filename)
            expectation(for: NSPredicate(format: "label CONTAINS %@", "，\(duration)，"), evaluatedWith: row)
        }
        waitForExpectations(timeout: 30)
    }

    func testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid() {
        let brand = app.buttons["library.brand"]
        XCTAssertTrue(brand.waitForExistence(timeout: 5))
        brand.tap()
        XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5))
        app.buttons["about.done"].tap()

        app.buttons["所有图片"].tap()
        let photo = app.buttons["media.sample-still.png"]
        XCTAssertTrue(photo.waitForExistence(timeout: 5))
        photo.tap()
        let close = app.buttons["photo.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1 / 1"].waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 5))
    }

    func testVideoSelectionSurvivesGridToggle() {
        let toggle = app.buttons["library.toggleLayout"]
        let movie = app.buttons["media.sample-motion.mp4"]
        XCTAssertTrue(movie.waitForExistence(timeout: 10))
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if app.scrollViews["library.videoGrid"].exists { toggle.tap() }
        app.buttons["library.select"].tap()
        movie.tap()
        XCTAssertTrue(movie.isSelected)
        toggle.tap()
        XCTAssertTrue(app.scrollViews["library.videoGrid"].waitForExistence(timeout: 5))
        XCTAssertTrue(movie.isSelected)
        XCTAssertEqual(app.buttons["selection.review"].label, "已选 1 项")
        toggle.tap()
        XCTAssertTrue(movie.isSelected)
        app.buttons["library.select"].tap()
    }

    func testPhotoGridStaysVisibleWhileSelecting() {
        app.buttons["所有图片"].tap()
        let photo = app.buttons["media.sample-still.png"]
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        app.buttons["library.select"].tap()
        XCTAssertTrue(app.scrollViews["library.photoGrid"].exists)
        photo.tap()
        XCTAssertTrue(photo.isSelected)
        XCTAssertEqual(app.buttons["selection.review"].label, "已选 1 项")
        XCTAssertFalse(app.buttons["photo.close"].exists)
        app.buttons["library.select"].tap()
        XCTAssertFalse(photo.isSelected)
        photo.tap()
        XCTAssertTrue(app.buttons["photo.close"].waitForExistence(timeout: 5))
    }

    /// Screenshots of the main screens, kept in the test results for reviewing
    /// the interface. Run alone with the "only" input of the UI-test workflow.
    func testCaptureMainScreens() {
        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        let motion = app.buttons["media.sample-motion.mp4"]
        XCTAssertTrue(motion.waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1.5)
        capture("01-library-videos")
        // The other video layout too, then back: the layout is remembered.
        let toggle = app.buttons["library.toggleLayout"]
        if toggle.waitForExistence(timeout: 5) {
            toggle.tap()
            Thread.sleep(forTimeInterval: 1.5)
            capture(app.scrollViews["library.videoGrid"].exists ? "01b-library-video-grid" : "01b-library-video-list")
            toggle.tap()
        }
        app.buttons["所有图片"].tap()
        XCTAssertTrue(app.buttons["media.sample-still.png"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        capture("02-library-images")
        app.buttons["文件夹"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        capture("03-library-folders")
        app.tabBars.buttons["传文件"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        capture("04-transfer")
        app.tabBars.buttons["媒体库"].tap()
        app.buttons["library.brand"].tap()
        XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        capture("05-about")
        app.buttons["about.done"].tap()

        // The player comes last: an Intel Mac's Simulator cannot run its
        // Vulkan renderer, and the screens above are still captured there.
        app.buttons["所有视频"].tap()
        XCTAssertTrue(motion.waitForExistence(timeout: 5))
        motion.tap()
        let next = app.buttons["player.nextFrame"]
        XCTAssertTrue(next.waitForExistence(timeout: 15))
        pausePlayback()
        Thread.sleep(forTimeInterval: 1)
        capture("06-player-paused")
        app.buttons["player.options"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        capture("07-player-options")
        app.buttons["player.settingsDone"].tap()
    }

    /// The Simulator has no motion sensors; `-prism-demo-tilt` swings the mark
    /// by itself. The screenshots are kept for checking the drawing.
    func testPrismMarkFollowsTilt() {
        app.terminate()
        app.launchArguments = ["-prism-sample-media", "-prism-demo-tilt"] + Self.chinese
        app.launch()
        let brand = app.buttons["library.brand"]
        XCTAssertTrue(brand.waitForExistence(timeout: 15))
        brand.tap()
        XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["about.mark"].waitForExistence(timeout: 5))
        for index in 0..<4 {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "about-mark-\(index)"
            shot.lifetime = .keepAlways
            add(shot)
            Thread.sleep(forTimeInterval: 0.6)
        }
    }

    /// The picker switches itself at once and the rest of the interface when the
    /// sheet holding it closes. Following the system again returns to the launch
    /// language. Opened from "About" (the "+" menu entry is checked in
    /// createEmptyFolder): presenting from that menu stalls the Intel Simulator.
    func testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain() {
        XCTAssertTrue(app.tabBars.buttons["媒体库"].waitForExistence(timeout: 5))
        chooseLanguage("language.en", pickerTitle: "Language")
        XCTAssertTrue(app.tabBars.buttons["Library"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Transfer"].exists)
        XCTAssertTrue(app.buttons["Videos"].waitForExistence(timeout: 5))
        keepScreenshot("language-live-en")

        // Arabic also turns the layout right to left.
        chooseLanguage("language.ar", pickerTitle: "اللغة")
        XCTAssertTrue(app.tabBars.buttons["المكتبة"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("language-live-ar")

        chooseLanguage("language.system", pickerTitle: "语言")
        XCTAssertTrue(app.tabBars.buttons["媒体库"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["所有视频"].waitForExistence(timeout: 5))
    }

    /// The main screens in several languages, launched the way iOS Settings
    /// starts the app in a chosen language, kept for reviewing layouts.
    func testCaptureLanguages() {
        // One language that fails to load must not lose the others' screenshots.
        continueAfterFailure = true
        let tabs = [
            "en": ("Library", "Transfer"), "zh-Hant": ("媒體庫", "傳檔案"), "ja": ("ライブラリ", "転送"),
            "de": ("Mediathek", "Übertragen"), "ru": ("Медиатека", "Передача"), "ar": ("المكتبة", "النقل"),
            "hi": ("लाइब्रेरी", "ट्रांसफ़र"), "th": ("คลัง", "ถ่ายโอน"), "vi": ("Thư viện", "Truyền"),
            "tr": ("Arşiv", "Aktar"),
        ]
        for code in ["en", "zh-Hant", "ja", "de", "ru", "ar", "hi", "th", "vi", "tr"] {
            let (library, transfer) = tabs[code]!
            app.terminate()
            app.launchArguments = ["-prism-sample-media", "-AppleLanguages", "(\(code))"]
            app.launch()
            XCTAssertTrue(app.tabBars.buttons[library].waitForExistence(timeout: 15), code)
            XCTAssertTrue(app.buttons["media.sample-motion.mp4"].waitForExistence(timeout: 15), code)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(code)-1-library")
            app.tabBars.buttons[transfer].tap()
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot("\(code)-2-transfer")
            app.tabBars.buttons[library].tap()
            app.buttons["library.brand"].tap()
            XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5), code)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(code)-3-about")
            app.buttons["about.done"].tap()
        }
    }

    func testEmptyFolderDeletionCanBeCancelledAndConfirmed() {
        let name = "UITest-Delete-" + UUID().uuidString
        app.buttons["文件夹"].tap()
        createEmptyFolder(named: name)
        let folder = app.buttons["folder.\(name)"]

        app.buttons["folder.options.\(name)"].tap()
        app.buttons["folder.delete.\(name)"].tap()
        XCTAssertTrue(app.buttons["folder.confirmDelete"].waitForExistence(timeout: 5))
        cancelConfirmationDialog(cancelButton: "folder.cancelDelete")
        XCTAssertTrue(folder.exists, "Cancelling deletion must preserve the empty folder.")
        XCTAssertFalse(app.buttons["folder.confirmDelete"].exists)

        app.buttons["folder.options.\(name)"].tap()
        app.buttons["folder.delete.\(name)"].tap()
        XCTAssertTrue(app.buttons["folder.confirmDelete"].waitForExistence(timeout: 5))
        app.buttons["folder.confirmDelete"].firstMatch.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: folder)
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.alerts["操作未完成"].exists)

        // Recreating the same path checks that confirmation removed the actual
        // directory, rather than only filtering its row out of the visible list.
        createEmptyFolder(named: name)
        folder.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["文件夹是空的"].waitForExistence(timeout: 10))
        app.buttons["library.settings"].tap()
        app.buttons["folder.deleteCurrent"].tap()
        XCTAssertTrue(app.buttons["folder.confirmDelete"].waitForExistence(timeout: 5))
        app.buttons["folder.confirmDelete"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: folder)
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.navigationBars[name].exists)
        XCTAssertFalse(app.alerts["操作未完成"].exists)
    }

    func testSelectionModeSelectsFoldersAndSelectAllDeletesThem() {
        let parent = "UITest-Select-" + UUID().uuidString
        app.buttons["文件夹"].tap()
        createEmptyFolder(named: parent)
        app.buttons["folder.\(parent)"].tap()
        XCTAssertTrue(app.navigationBars[parent].waitForExistence(timeout: 5))
        createEmptyFolder(named: "A", in: parent)
        createEmptyFolder(named: "B", in: parent)

        // A page holding only folders can enter selection mode, and a tap marks
        // a folder instead of opening it.
        let select = app.buttons["library.select"]
        XCTAssertTrue(select.isEnabled)
        select.tap()
        let first = app.buttons["folder.\(parent)/A"]
        first.tap()
        XCTAssertEqual(app.buttons["selection.review"].label, "已选 1 项")
        XCTAssertTrue(app.navigationBars[parent].exists)
        XCTAssertTrue(first.isSelected)
        first.tap()
        XCTAssertEqual(app.buttons["selection.review"].label, "已选 0 项")
        XCTAssertFalse(app.buttons["selection.delete"].isEnabled)

        app.buttons["selection.all"].tap()
        XCTAssertEqual(app.buttons["selection.review"].label, "已选 2 项")
        XCTAssertFalse(app.buttons["selection.move"].isEnabled, "Folders cannot be moved.")
        app.buttons["selection.delete"].tap()
        let confirm = app.buttons["selection.confirmDelete"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.firstMatch.tap()

        // Removing both subfolders empties the parent, which is cleaned up like
        // after any other deletion, so the browser returns to the library root.
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["folder.\(parent)"])
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.alerts["操作未完成"].exists)
    }

    func testDeletingLastVideoAutomaticallyRemovesFolderAndReturnsToParent() {
        let name = "UITest-AutoPrune-" + UUID().uuidString
        let filename = "sample-legacy.avi"
        app.buttons["文件夹"].tap()
        createEmptyFolder(named: name)

        app.buttons["所有视频"].tap()
        let search = searchField
        search.tap()
        search.typeText(filename)
        let sourceOptions = app.buttons["file.options.\(filename)"]
        XCTAssertTrue(sourceOptions.waitForExistence(timeout: 10))
        sourceOptions.tap()
        app.buttons["file.move.\(filename)"].tap()
        let destination = app.buttons["move.destination.\(name)"]
        XCTAssertTrue(destination.waitForExistence(timeout: 10))
        destination.tap()

        let clearSearch = app.buttons["清除搜索"].firstMatch
        expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: clearSearch)
        waitForExpectations(timeout: 10)
        clearSearch.tap()
        app.buttons["文件夹"].tap()
        let folder = app.buttons["folder.\(name)"]
        XCTAssertTrue(folder.waitForExistence(timeout: 10))
        folder.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))

        // Moving a bundled sample into a newly created directory gives this
        // test a real, uniquely owned source folder with exactly one video.
        let path = name + "/" + filename
        let insideOptions = app.buttons["file.options.\(path)"]
        XCTAssertTrue(insideOptions.waitForExistence(timeout: 10))
        insideOptions.tap()
        app.buttons["file.delete.\(path)"].tap()
        let confirmation = app.buttons["file.confirmDelete"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.firstMatch.tap()

        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: folder)
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.navigationBars[name].exists)
        XCTAssertFalse(app.alerts["操作未完成"].exists)
    }

    func testVariableFrameRateUsesEstimatedNumberFromFirstPause() {
        openVideo("sample-variable.mkv")
        pausePlayback()
        let frame = app.staticTexts["player.frameNumber"]
        XCTAssertTrue(frame.waitForExistence(timeout: 5))
        XCTAssertTrue(frame.label.hasPrefix("约"), frame.label)
        app.buttons["player.previousFrame"].tap()
        XCTAssertTrue(frame.label.hasPrefix("约"), frame.label)
    }

    func testAccurateFrameStepAndScrubKeepsPausedState() {
        openVideo("sample-motion.mp4")
        let next = app.buttons["player.nextFrame"]
        XCTAssertTrue(next.waitForExistence(timeout: 15))
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: next)
        waitForExpectations(timeout: 20)
        let playPause = app.buttons["player.playPause"]
        pausePlayback()
        let clock = app.staticTexts["player.currentTime"]
        let before = clock.label
        // A slow Simulator may play to the last frame first; step back from there.
        let atEnd = seconds(before) >= seconds(app.staticTexts["player.duration"].label)
        (atEnd ? app.buttons["player.previousFrame"] : next).tap()
        expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: clock)
        waitForExpectations(timeout: 5)
        let timeline = app.descendants(matching: .any)["player.timeline"]
        XCTAssertTrue(timeline.exists)
        let start = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        let end = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: end)
        expectation(for: NSPredicate { _, _ in
            self.seconds(clock.label) > 2 && playPause.label == "播放"
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 15)
        app.buttons["player.previousFrame"].tap()
        XCTAssertEqual(playPause.label, "播放")
    }

    func testUSBTransferInstructionsAreReachable() {
        app.tabBars.buttons["传文件"].tap()
        app.buttons["transfer.usbHelp"].tap()
        XCTAssertTrue(app.navigationBars["USB 传文件"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Mac"].exists)
        XCTAssertTrue(app.staticTexts["Windows"].exists)
    }

    func testImportEntryPointsAreNotDuplicated() {
        app.buttons["文件夹"].tap()
        let name = "UITest-Import-" + UUID().uuidString
        createEmptyFolder(named: name)
        app.buttons["folder.\(name)"].tap()
        XCTAssertTrue(app.staticTexts["文件夹是空的"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(identifier: "library.import").count, 1)
        XCTAssertFalse(app.buttons["导入文件"].exists)
        XCTAssertFalse(app.buttons["从电脑传入"].exists)

        app.tabBars.buttons["传文件"].tap()
        XCTAssertTrue(app.buttons["transfer.fileImport"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "transfer.fileImport").count, 1)
        XCTAssertEqual(app.buttons.matching(identifier: "transfer.usbHelp").count, 1)
        XCTAssertEqual(app.navigationBars.buttons.matching(identifier: "从文件导入").count, 0)
    }

    func testPinchZoomAndResetKeepPausedVideo() {
        openVideo("sample-motion.mp4")
        app.buttons["player.nextFrame"].tap()
        let playPause = app.buttons["player.playPause"]
        expectation(for: NSPredicate(format: "label == %@", "播放"), evaluatedWith: playPause)
        waitForExpectations(timeout: 5)
        let video = app.descendants(matching: .any)["player.video"]
        video.pinch(withScale: 2.5, velocity: 2)
        expectation(for: NSPredicate { _, _ in
            (video.value as? String)?.contains("已放大") == true
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(playPause.label, "播放")
        let reset = app.buttons["player.resetZoom"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        reset.tap()
        expectation(for: NSPredicate { _, _ in
            (video.value as? String)?.contains("完整画面") == true
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(playPause.label, "播放")
    }

    func testScreenSwipeSeeksBothWaysAndPreservesPause() {
        openVideo("sample-motion.mp4")
        app.buttons["player.nextFrame"].tap()
        let playPause = app.buttons["player.playPause"]
        expectation(for: NSPredicate(format: "label == %@", "播放"), evaluatedWith: playPause)
        waitForExpectations(timeout: 5)
        let clock = app.staticTexts["player.currentTime"]
        let before = seconds(clock.label)
        let video = app.descendants(matching: .any)["player.video"]
        let start = video.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.43))
        let end = video.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.43))
        start.press(forDuration: 0.05, thenDragTo: end)
        expectation(for: NSPredicate { _, _ in
            self.seconds(clock.label) > before + 0.3 && playPause.isEnabled && playPause.label == "播放"
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 15)
        let advanced = seconds(clock.label)
        end.press(forDuration: 0.05, thenDragTo: start)
        expectation(for: NSPredicate { _, _ in
            self.seconds(clock.label) < advanced - 0.3 && playPause.isEnabled && playPause.label == "播放"
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 15)
        XCTAssertFalse(app.staticTexts["player.fastPlayback"].exists)
        XCTAssertTrue((video.value as? String)?.contains("完整画面") == true)
    }

    func testSlowDiagonalDragAndHoldTransitionKeepPausedState() {
        openVideo("sample-motion.mp4")
        app.buttons["player.nextFrame"].tap()
        let playPause = app.buttons["player.playPause"]
        expectation(for: NSPredicate(format: "label == %@", "播放"), evaluatedWith: playPause)
        waitForExpectations(timeout: 5)
        let clock = app.staticTexts["player.currentTime"]
        let before = seconds(clock.label)
        let video = app.descendants(matching: .any)["player.video"]
        let start = video.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.42))
        let end = video.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.46))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
        expectation(for: NSPredicate { _, _ in
            self.seconds(clock.label) > before + 0.5 && playPause.isEnabled && playPause.label == "播放"
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 15)
        let advanced = seconds(clock.label)
        // Begin as a stationary 2× hold, then move left. Seeking must take over
        // the same touch and restore the original paused state on finger-up.
        end.press(forDuration: 0.55, thenDragTo: start, withVelocity: .slow, thenHoldForDuration: 0)
        expectation(for: NSPredicate { _, _ in
            self.seconds(clock.label) < advanced - 0.2 && playPause.isEnabled && playPause.label == "播放"
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 15)
        XCTAssertFalse(app.staticTexts["player.fastPlayback"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["player.screenSeekPreview"].exists)
    }

    func testScreenSwipeRestoresPlayingStateWithHiddenControls() {
        openVideo("sample-motion.mp4")
        enableLooping()
        let playPause = app.buttons["player.playPause"]
        if playPause.label == "播放" { playPause.tap() }
        let close = app.buttons["player.close"]
        expectation(for: NSPredicate { _, _ in !close.isHittable }, evaluatedWith: nil)
        waitForExpectations(timeout: 6)
        let video = app.descendants(matching: .any)["player.video"]
        let start = video.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.43))
        let end = video.coordinate(withNormalizedOffset: CGVector(dx: 0.60, dy: 0.43))
        start.press(forDuration: 0.05, thenDragTo: end)
        expectation(for: NSPredicate { _, _ in
            playPause.isEnabled && playPause.label == "暂停" && close.isHittable
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 15)
        XCTAssertFalse(app.descendants(matching: .any)["player.screenSeekPreview"].exists)
        XCTAssertFalse(app.staticTexts["player.fastPlayback"].exists)
    }

    func testGestureGuideOpensFromOptionsAndReturnsToPausedVideo() {
        openVideo("sample-motion.mp4")
        pausePlayback()
        let playPause = app.buttons["player.playPause"]
        app.buttons["player.options"].tap()
        let entry = app.buttons["player.openGestureGuide"]
        revealByScrolling(entry)
        entry.tap()
        XCTAssertTrue(app.navigationBars["操作手势"].waitForExistence(timeout: 5))
        let guide = app.scrollViews["player.gestureGuide.scroll"]
        XCTAssertTrue(guide.exists)
        app.buttons["player.gestureGuide.done"].tap()
        expectation(for: NSPredicate { _, _ in
            playPause.isHittable && playPause.label == "播放"
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        XCTAssertFalse(app.navigationBars["操作手势"].exists)
        XCTAssertTrue(app.buttons["player.nextFrame"].isEnabled)
    }

    /// 文件信息 lists the decoder, the dropped frames and how long the first
    /// frame took after the player opened.
    func testFileInfoShowsFirstFrameTime() {
        openVideo("sample-motion.mp4")
        pausePlayback()
        app.buttons["player.options"].tap()
        // Shown once the sheet has read the engine (it rereads every second).
        let decoding = app.descendants(matching: .any).matching(identifier: "player.decoding").firstMatch
        revealByScrolling(decoding)
        expectation(for: NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "丢帧", "首帧"),
                    evaluatedWith: decoding)
        waitForExpectations(timeout: 5)
        app.buttons["player.settingsDone"].tap()
    }

    /// Reports the first-frame time without the shader cache and with one that
    /// starts empty, for the first and the second player of a launch. The second
    /// player is where the cache helps. Nothing about timing is asserted: the
    /// Simulator compiles on the Mac's GPU, so only the difference between the
    /// two second players means something, and a phone has to be measured itself.
    func testShaderCacheFirstFrameTimes() {
        var lines: [String] = []
        for (name, argument) in [("no cache", "-prism-no-shader-cache"), ("cache", "-prism-fresh-shader-cache")] {
            app.terminate()
            app.launchArguments = ["-prism-sample-media", argument] + Self.chinese
            app.launch()
            XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 15))
            for player in 1...2 {
                if player == 1 {
                    openVideo("sample-motion.mp4")
                } else {
                    // The search is kept, so the row is still listed.
                    let row = app.buttons["media.sample-motion.mp4"]
                    XCTAssertTrue(row.waitForExistence(timeout: 10))
                    row.tap()
                    waitForPlayer()
                }
                lines.append("\(name), player \(player): \(firstFrameSeconds()) s")
                let close = app.buttons["player.close"]
                close.tap()
                expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: close)
                waitForExpectations(timeout: 10)
            }
        }
        let report = lines.joined(separator: "\n")
        print("First frame times\n" + report)
        let attachment = XCTAttachment(string: report)
        attachment.name = "First frame times"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testLongPressTemporarilyPlaysThenRestoresPauseAndRate() {
        openVideo("sample-motion.mp4")
        app.buttons["player.nextFrame"].tap()
        let playPause = app.buttons["player.playPause"]
        expectation(for: NSPredicate(format: "label == %@", "播放"), evaluatedWith: playPause)
        waitForExpectations(timeout: 5)
        rewindToStart()
        let clock = app.staticTexts["player.currentTime"]
        let before = seconds(clock.label)
        let video = app.descendants(matching: .any)["player.video"]
        XCTAssertTrue(video.exists)
        video.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.9)
        expectation(for: NSPredicate { _, _ in
            self.seconds(clock.label) > before + 0.2 && playPause.label == "播放"
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.staticTexts["player.fastPlayback"].exists)
        XCTAssertEqual(app.buttons["player.rate"].value as? String, "1×")
    }

    func testPortraitVideoFillsUprightScreenWithoutRotateButton() {
        assertPortraitPlayback(filename: "sample-portrait.mov")
    }

    func testLandscapeVideoRotatesToLandscapeAndBack() {
        assertLandscapeRotation(filename: "sample-motion.mp4")
    }

    func testRotatedLandscapeEncodingStaysPortrait() {
        assertPortraitPlayback(filename: "sample-rotated.mov")
    }

    func testPlayingControlsAutoHideAndVideoTapRestoresThem() {
        openVideo("sample-motion.mp4")
        enableLooping()
        let playPause = app.buttons["player.playPause"]
        if playPause.label == "播放" { playPause.tap() }
        let close = app.buttons["player.close"]
        expectation(for: NSPredicate { _, _ in !close.isHittable }, evaluatedWith: nil)
        waitForExpectations(timeout: 6)
        let video = app.descendants(matching: .any)["player.video"]
        video.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        expectation(for: NSPredicate { _, _ in close.isHittable }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(playPause.label, "暂停")
    }

    func testPausedControlsRemainVisibleBeyondAutoHideDelay() {
        openVideo("sample-motion.mp4")
        app.buttons["player.nextFrame"].tap()
        let playPause = app.buttons["player.playPause"]
        expectation(for: NSPredicate(format: "label == %@", "播放"), evaluatedWith: playPause)
        waitForExpectations(timeout: 5)
        let close = app.buttons["player.close"]
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in !close.isHittable }, object: nil)
        hidden.isInverted = true
        wait(for: [hidden], timeout: 3.5)
        XCTAssertTrue(app.buttons["player.nextFrame"].isHittable)
    }

    func testCurrentListSwitchesVideosAndKeepsSearch() {
        let search = searchField
        search.tap()
        search.typeText("sample-")
        let motion = app.buttons["media.sample-motion.mp4"]
        XCTAssertTrue(motion.waitForExistence(timeout: 10))
        motion.tap()
        XCTAssertTrue(app.buttons["player.options"].waitForExistence(timeout: 10))
        app.buttons["player.options"].tap()
        app.buttons["player.queue"].tap()
        XCTAssertTrue(app.navigationBars["当前列表"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["player.queue.sample-still.png"].exists)
        app.buttons["player.queue.sample-portrait.mov"].tap()
        let filename = app.staticTexts["player.filename"]
        expectation(for: NSPredicate(format: "label == %@", "sample-portrait"), evaluatedWith: filename)
        waitForExpectations(timeout: 15)
        app.buttons["player.close"].tap()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "sample-")
    }

    func testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo() {
        openVideo("sample-motion.mp4")
        app.buttons["player.options"].tap()
        let capture = app.buttons["player.captureFrame"]
        XCTAssertTrue(capture.waitForExistence(timeout: 10))
        capture.tap()
        XCTAssertTrue(app.buttons["player.frame.saveFiles"].waitForExistence(timeout: 15))
        app.buttons["player.frame.done"].tap()
        let playPause = app.buttons["player.playPause"]
        expectation(for: NSPredicate(format: "label == %@", "播放"), evaluatedWith: playPause)
        waitForExpectations(timeout: 5)
    }

    // Temporary diagnostics: why saving a frame stops the app in the Simulator.
    private func relaunchForDiagnosis(_ name: String, arguments: [String] = [], environment: [String: String] = [:]) {
        print("PRISM-DIAG \(name) start")
        app.terminate()
        app.launchArguments = ["-prism-sample-media", "-prism-diagnose"] + arguments + Self.chinese
        app.launchEnvironment = environment
        app.launch()
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 15))
    }

    private func diagnoseCapture(_ name: String, environment: [String: String] = [:]) {
        relaunchForDiagnosis(name, environment: environment)
        openVideo("sample-motion.mp4")
        Thread.sleep(forTimeInterval: 1)
        app.buttons["player.options"].tap()
        let capture = app.buttons["player.captureFrame"]
        XCTAssertTrue(capture.waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: capture)
        waitForExpectations(timeout: 10)
        print("PRISM-DIAG \(name) tapping capture")
        capture.tap()
        let saved = app.buttons["player.frame.saveFiles"].waitForExistence(timeout: 15)
        print("PRISM-DIAG \(name) saved=\(saved) state=\(app.state.rawValue)")
        XCTAssertTrue(saved)
    }

    func testDiagnoseFrameExport() {
        diagnoseCapture("export")
    }

    func testDiagnoseFrameExportWithMetalValidation() {
        diagnoseCapture("export-validation", environment: ["MTL_DEBUG_LAYER": "1", "MVK_CONFIG_LOG_LEVEL": "3"])
    }

    private func diagnoseLoop(_ name: String, arguments: [String] = []) {
        relaunchForDiagnosis(name, arguments: arguments)
        openVideo("sample-motion.mp4")
        enableLooping()
        let playPause = app.buttons["player.playPause"]
        if playPause.label == "播放" { playPause.tap() }
        let timeline = app.descendants(matching: .any)["player.timeline"]
        var values: [String] = []
        for _ in 0..<14 {
            // Hidden controls mean time kept moving: they hide on progress.
            values.append(timeline.exists ? ((timeline.value as? String) ?? "?") : "hidden")
            Thread.sleep(forTimeInterval: 0.6)
        }
        print("PRISM-DIAG \(name) values: " + values.joined(separator: " | "))
    }

    func testDiagnoseLoopWrap() {
        diagnoseLoop("loop")
    }

    func testDiagnoseLoopWrapWithoutAudio() {
        diagnoseLoop("loop-no-audio", arguments: ["-prism-diagnose-no-audio"])
    }

    func testDiagnoseClearViewInspection() {
        relaunchForDiagnosis("clear-view")
        openVideo("sample-motion.mp4")
        app.buttons["player.nextFrame"].tap()
        let clear = app.buttons["player.clearView"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        if !clear.isSelected { clear.tap() }
        Thread.sleep(forTimeInterval: 4)
        print("PRISM-DIAG clear-view state=\(app.state.rawValue)")
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
    }

    func testPausedQuickCaptureOpensFrameSheet() {
        openVideo("sample-motion.mp4")
        app.buttons["player.nextFrame"].tap()
        let quickCapture = app.buttons["player.quickCapture"]
        XCTAssertTrue(quickCapture.waitForExistence(timeout: 10))
        quickCapture.tap()
        XCTAssertTrue(app.buttons["player.frame.saveFiles"].waitForExistence(timeout: 15))
        app.buttons["player.frame.done"].tap()
        XCTAssertTrue(quickCapture.waitForExistence(timeout: 5))
    }

    func testRateChipChangesSpeedInPlace() {
        openVideo("sample-motion.mp4")
        let rate = app.buttons["player.rate"]
        XCTAssertTrue(rate.waitForExistence(timeout: 5))
        XCTAssertEqual(rate.value as? String, "1×")
        rate.tap()
        let faster = app.buttons["player.rate.1.5×"]
        XCTAssertTrue(faster.waitForExistence(timeout: 5))
        faster.tap()
        expectation(for: NSPredicate(format: "value == %@", "1.5×"), evaluatedWith: rate)
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: faster)
        waitForExpectations(timeout: 5)
    }

    func testABEditorSetsAnIntervalWithoutReopeningTheSheet() {
        openVideo("sample-motion.mp4")
        app.buttons["player.nextFrame"].tap()
        let playPause = app.buttons["player.playPause"]
        expectation(for: NSPredicate(format: "label == %@", "播放"), evaluatedWith: playPause)
        waitForExpectations(timeout: 5)
        app.buttons["player.options"].tap()
        let entry = app.buttons["player.abLoop"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()
        let pointA = app.buttons["player.loopStart"]
        XCTAssertTrue(pointA.waitForExistence(timeout: 5))
        pointA.tap()
        let timeline = app.descendants(matching: .any)["player.timeline"]
        let start = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        let end = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: end)
        let pointB = app.buttons["player.loopEnd"]
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: pointB)
        waitForExpectations(timeout: 10)
        pointB.tap()
        expectation(for: NSPredicate { _, _ in (pointB.value as? String)?.contains(":") == true }, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
        app.buttons["player.abDone"].tap()
        XCTAssertFalse(app.buttons["player.loopStart"].exists)
    }

    func testVerticalSwipeSwitchesVideosInTheCurrentList() {
        let search = searchField
        search.tap()
        search.typeText("sample-")
        let motion = app.buttons["media.sample-motion.mp4"]
        XCTAssertTrue(motion.waitForExistence(timeout: 10))
        motion.tap()
        let ready = app.buttons["player.nextFrame"]
        XCTAssertTrue(ready.waitForExistence(timeout: 15))
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: ready)
        waitForExpectations(timeout: 20)
        let filename = app.staticTexts["player.filename"]
        let first = filename.label
        let video = app.descendants(matching: .any)["player.video"]
        video.swipeUp()
        if app.staticTexts["player.notice"].waitForExistence(timeout: 2) {
            // The opened clip was the last one; go the other way.
            video.swipeDown()
        }
        expectation(for: NSPredicate(format: "label != %@", first), evaluatedWith: filename)
        waitForExpectations(timeout: 15)
    }

    /// 看清 survives a frame step and a switch to the next video, and a
    /// second tap turns it off. It is remembered, so a previous run may have
    /// left it on.
    func testClearViewStaysOnUntilTurnedOff() {
        let search = searchField
        search.tap()
        search.typeText("sample-")
        let motion = app.buttons["media.sample-motion.mp4"]
        XCTAssertTrue(motion.waitForExistence(timeout: 10))
        motion.tap()
        let next = app.buttons["player.nextFrame"]
        XCTAssertTrue(next.waitForExistence(timeout: 15))
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: next)
        waitForExpectations(timeout: 20)
        next.tap() // Paused: the frame is shown from the inspection picture.
        let clear = app.buttons["player.clearView"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        if clear.isSelected { clear.tap() }
        XCTAssertFalse(clear.isSelected)
        clear.tap()
        XCTAssertTrue(clear.isSelected)
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("clear-view-on")

        let filename = app.staticTexts["player.filename"]
        let first = filename.label
        let video = app.descendants(matching: .any)["player.video"]
        video.swipeUp()
        if app.staticTexts["player.notice"].waitForExistence(timeout: 2) { video.swipeDown() }
        expectation(for: NSPredicate(format: "label != %@", first), evaluatedWith: filename)
        waitForExpectations(timeout: 15)
        let switched = app.buttons["player.clearView"]
        if !switched.waitForExistence(timeout: 3) { app.descendants(matching: .any)["player.video"].tap() }
        XCTAssertTrue(switched.waitForExistence(timeout: 5))
        XCTAssertTrue(switched.isSelected, "看清 stays on in the next video")
        switched.tap()
        XCTAssertFalse(switched.isSelected)
    }

    private var searchField: XCUIElement { app.searchFields.firstMatch }

    /// iOS 26 shows a confirmation dialog as a popover without its cancel
    /// button; tapping outside it cancels. Some releases also list each dialog
    /// button twice, nested, so the first match is tapped.
    private func cancelConfirmationDialog(cancelButton identifier: String) {
        let cancel = app.buttons[identifier].firstMatch
        if cancel.exists {
            cancel.tap()
            return
        }
        let outside = app.otherElements["PopoverDismissRegion"].firstMatch
        if outside.exists {
            outside.tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        }
    }

    /// About → Language → a row; checks the picker switched at once, then goes
    /// back and closes About, which applies the language to the interface.
    private func chooseLanguage(_ row: String, pickerTitle: String) {
        let brand = app.buttons["library.brand"]
        XCTAssertTrue(brand.waitForExistence(timeout: 10))
        brand.tap()
        let entry = app.buttons["about.language"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()
        let choice = app.buttons[row]
        revealByScrolling(choice)
        choice.tap()
        let picker = app.navigationBars[pickerTitle]
        let shown = picker.waitForExistence(timeout: 8)
        keepScreenshot("picker-" + row)
        if !shown {
            // What is on screen instead, for the test report.
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "tree-" + row
            tree.lifetime = .keepAlways
            add(tree)
        }
        XCTAssertTrue(shown, "The language list stays open, titled \(pickerTitle)")
        XCTAssertTrue(choice.isSelected)
        picker.buttons.firstMatch.tap()
        let done = app.buttons["about.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
    }

    private func keepScreenshot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func enableLooping() {
        app.buttons["player.options"].tap()
        let endAction = app.buttons["player.endAction"]
        XCTAssertTrue(endAction.waitForExistence(timeout: 5))
        endAction.tap()
        let loop = app.buttons["单条循环"]
        XCTAssertTrue(loop.waitForExistence(timeout: 5))
        loop.tap()
        app.buttons["player.settingsDone"].tap()
    }

    /// Playing, the controls hide after 3 seconds, and on a slow Simulator a tap
    /// aimed at a control just before that lands just after it: it then only
    /// shows the controls again. Taps go to the button's place on the screen,
    /// which never fails, until the button itself says 播放. Paused, the
    /// controls stay up.
    private func pausePlayback() {
        let playPause = app.buttons["player.playPause"]
        let video = app.descendants(matching: .any)["player.video"]
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        for _ in 0..<5 {
            if let button = try? playPause.snapshot() {
                if button.label == "播放" { return }
                origin.withOffset(CGVector(dx: button.frame.midX, dy: button.frame.midY)).tap()
                _ = waitForLabel(playPause, "播放", timeout: 2)
            } else if let picture = try? video.snapshot() {
                // Hidden controls: a tap on the picture shows them.
                origin.withOffset(CGVector(dx: picture.frame.midX, dy: picture.frame.midY)).tap()
                _ = playPause.waitForExistence(timeout: 2)
            } else {
                break
            }
        }
        XCTAssertEqual((try? playPause.snapshot())?.label, "播放", "The video did not pause")
    }

    private func waitForLabel(_ element: XCUIElement, _ label: String, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label),
                                                    object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Lists and forms create rows lazily; expand or scroll the sheet until the
    /// row exists.
    private func revealByScrolling(_ element: XCUIElement) {
        var attempts = 0
        while !element.waitForExistence(timeout: 1.5) && attempts < 4 {
            app.swipeUp()
            attempts += 1
        }
        XCTAssertTrue(element.exists)
    }

    private func createEmptyFolder(named name: String, in parent: String? = nil) {
        app.buttons["library.import"].tap()
        XCTAssertTrue(app.buttons["folder.new"].waitForExistence(timeout: 5))
        app.buttons["folder.new"].tap()
        let prompt = app.alerts["新建文件夹"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        // iOS 26 releases differ: some drop the identifiers of an alert's text
        // field and buttons, others list each button twice, nested.
        let field = prompt.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        prompt.buttons["创建"].firstMatch.tap()
        let path = parent.map { $0 + "/" + name } ?? name
        XCTAssertTrue(app.buttons["folder.\(path)"].waitForExistence(timeout: 10))
    }

    private func openVideo(_ filename: String) {
        let search = searchField
        search.tap()
        search.typeText(filename)
        let row = app.buttons["media.\(filename)"]
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        waitForPlayer()
    }

    /// The 3-second sample can end while the Simulator opens the player and
    /// the test waits for idle. Dragging the timeline to its start keeps the pause.
    private func rewindToStart() {
        let clock = app.staticTexts["player.currentTime"]
        let timeline = app.descendants(matching: .any)["player.timeline"]
        XCTAssertTrue(timeline.waitForExistence(timeout: 5))
        let start = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: timeline.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)))
        expectation(for: NSPredicate { _, _ in self.seconds(clock.label) < 1 }, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
    }

    private func waitForPlayer() {
        let ready = app.buttons["player.nextFrame"]
        XCTAssertTrue(ready.waitForExistence(timeout: 15))
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: ready)
        waitForExpectations(timeout: 20)
    }

    /// The first-frame time that 文件信息 shows, read while paused.
    private func firstFrameSeconds() -> String {
        pausePlayback()
        app.buttons["player.options"].tap()
        let decoding = app.descendants(matching: .any).matching(identifier: "player.decoding").firstMatch
        revealByScrolling(decoding)
        expectation(for: NSPredicate(format: "label CONTAINS %@", "首帧"), evaluatedWith: decoding)
        waitForExpectations(timeout: 5)
        let label = decoding.label
        app.buttons["player.settingsDone"].tap()
        guard let range = label.range(of: "首帧 [0-9.]+ 秒", options: .regularExpression) else { return label }
        return label[range].replacingOccurrences(of: "首帧 ", with: "").replacingOccurrences(of: " 秒", with: "")
    }

    private func assertPortraitPlayback(filename: String) {
        openVideo(filename)
        let video = app.descendants(matching: .any)["player.video"]
        expectation(for: NSPredicate { _, _ in
            let frame = self.app.frame
            return frame.height > frame.width && video.frame.height > frame.height * 0.7
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.buttons["player.fullscreenToggle"].exists,
                       "Portrait and rotated-portrait videos already fill an upright phone.")
    }

    private func assertLandscapeRotation(filename: String) {
        openVideo(filename)
        let toggle = app.buttons["player.fullscreenToggle"]
        if app.horizontalSizeClass == .regular {
            XCTAssertFalse(toggle.waitForExistence(timeout: 2),
                           "Wide screens (iPad, an unfolded iPhone Duo) already give landscape video room.")
            return
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.tap()
        let fullscreen = app.descendants(matching: .any)["player.fullscreen"]
        XCTAssertTrue(fullscreen.waitForExistence(timeout: 5))
        let video = app.descendants(matching: .any)["player.video"]
        expectation(for: NSPredicate { _, _ in
            let frame = self.app.frame
            return frame.width > frame.height && video.frame.height > frame.height * 0.7
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
        if !app.buttons["player.fullscreenToggle"].isHittable {
            video.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        app.buttons["player.fullscreenToggle"].tap()
        expectation(for: NSPredicate { _, _ in self.app.frame.height > self.app.frame.width }, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.descendants(matching: .any)["player.fullscreen"].exists)
    }

    private func seconds(_ value: String) -> Double {
        value.split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) }
    }
}
