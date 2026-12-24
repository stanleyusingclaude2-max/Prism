import XCTest

final class PlayitUITests: XCTestCase {
    private var app: XCUIApplication!
    /// Audits every page of which a picture is kept.
    private var auditsPages = false
    /// The app's own buttons that the audits found to take touches on less than
    /// 44 points. What stands in the system's bars follows the system's sizes.
    private var smallButtons: [String] = []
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
        // iOS 26 lists some dialog buttons twice, nested.
        let visible = app.buttons["selection.visibleOnly"].firstMatch
        XCTAssertTrue(visible.waitForExistence(timeout: 5))
        XCTAssertEqual(app.alerts.count, 0)
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("50-delete-scope")
        visible.tap()
        // Never confirm a destructive action in this scope regression test.
        answerDeletion("删除 1 个文件？", with: "取消", picture: "51-delete-file")
        XCTAssertTrue(second.exists)
    }

    func testImportAndSettingsAreSeparate() {
        app.buttons["library.settings"].tap()
        XCTAssertTrue(app.buttons["library.language"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["library.about"].exists)
        XCTAssertFalse(app.buttons["folder.new"].exists)
    }

    func testDirectStepSizeSelection() {
        openVideo("sample-motion.mp4")
        stepToPause()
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
        for (filename, seconds) in [("sample-variable.mkv", 1), ("sample-legacy.avi", 2)] {
            // Another test may have left a moved copy of the sample in a folder.
            let row = app.buttons.matching(identifier: "media.\(filename)").firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), filename)
            // As VoiceOver reads it: "1秒钟", not "0:01".
            expectation(for: NSPredicate(format: "label MATCHES %@", ".*，\(seconds) ?秒.*"), evaluatedWith: row)
        }
        waitForExpectations(timeout: 30)
    }

    func testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid() {
        let brand = app.buttons["library.brand"]
        XCTAssertTrue(brand.waitForExistence(timeout: 5))
        // The mark is 25 points wide. A name that could shrink became a thin
        // line beside it.
        XCTAssertGreaterThan(brand.frame.width, 60)
        // The end of the name, not the middle: it once reached beyond the button.
        brand.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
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
        let topRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'media.'")).firstMatch
        XCTAssertTrue(topRow.waitForExistence(timeout: 10))
        // On a closed iPhone Duo the bar for the selection covers the last row,
        // and a tap meant for it lands on "全选".
        let movie = app.buttons[topRow.identifier]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if app.scrollViews["library.videoGrid"].exists { toggle.tap() }
        app.buttons["library.select"].tap()
        movie.tap()
        XCTAssertTrue(movie.isSelected)
        touchBeside(toggle)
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
        let motion = app.buttons["media.sample-motion.mp4"]
        XCTAssertTrue(motion.waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1.5)
        keepScreenshot("01-library-videos")
        checkHeaderEndsWithTheSearchField()
        // The tiles of the grid, which an iPad begins with, have several places.
        if !app.scrollViews["library.videoGrid"].exists {
            XCTAssertEqual(motion.frame.minX, searchField.frame.minX, accuracy: 1)
        }
        // Until 0.3.13 "+" was a dark icon on the dark bar before iOS 26. It
        // could be tapped, so every other check passed.
        for identifier in ["library.select", "library.settings", "library.import"] {
            XCTAssertGreaterThan(brightness(of: app.buttons[identifier]).brightest, 0.7, "\(identifier) can hardly be seen")
        }
        // The other video layout too, then back: the layout is remembered.
        let toggle = app.buttons["library.toggleLayout"]
        if toggle.waitForExistence(timeout: 5) {
            toggle.tap()
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot(app.scrollViews["library.videoGrid"].exists ? "01b-library-video-grid" : "01b-library-video-list")
            toggle.tap()
        }
        app.buttons["所有图片"].tap()
        XCTAssertTrue(app.buttons["media.sample-still.png"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("02-library-images")
        app.buttons["文件夹"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        keepScreenshot("03-library-folders")
        tab("传文件").tap()
        Thread.sleep(forTimeInterval: 1.5)
        keepScreenshot("04-transfer")
        tab("媒体库").tap()
        app.buttons["library.brand"].tap()
        XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("05-about")
        // A page opened inside the sheet, with a title too long for the bar.
        let license = app.buttons["about.license.THIRD-PARTY-NOTICES"]
        revealByScrolling(license)
        license.tap()
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("05b-about-license")
        goBack(from: "第三方组件说明")
        XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5))
        app.buttons["about.done"].tap()

        // The player comes last: an Intel Mac's Simulator cannot run its
        // Vulkan renderer, and the screens above are still captured there.
        app.buttons["所有视频"].tap()
        XCTAssertTrue(motion.waitForExistence(timeout: 5))
        motion.tap()
        waitForPlayer()
        pausePlayback()
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("06-player-paused")
        // Upright, the picture ends above the times.
        checkTimes(standOnThePicture: false)
        app.buttons["player.options"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        keepScreenshot("07-player-options")
        app.buttons["player.settingsDone"].tap()
    }

    /// The main screens at the largest standard text size, at an accessibility
    /// size and at the largest one of all, kept for checking that nothing is
    /// cut off. The launch argument sets the size the way Settings does for
    /// this app.
    func testCaptureLargeText() {
        continueAfterFailure = true
        for (label, size) in [("xxxl", "UICTContentSizeCategoryXXXL"),
                              ("ax2", "UICTContentSizeCategoryAccessibilityL"),
                              ("ax5", "UICTContentSizeCategoryAccessibilityXXXL")] {
            app.terminate()
            app.launchArguments = ["-prism-sample-media", "-UIPreferredContentSizeCategoryName", size] + Self.chinese
            app.launch()
            // Three rows fit at the largest size, and the list makes the others
            // only when they come into view.
            let topRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'media.'")).firstMatch
            XCTAssertTrue(topRow.waitForExistence(timeout: 15), label)
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot("\(label)-1-library")
            if label == "ax5" {
                // The titles take more room than the control's usual 32 points.
                let categories = app.segmentedControls["library.category"]
                XCTAssertGreaterThan(categories.frame.height, 34, "The category titles are cut off")
            }
            let select = app.buttons["library.select"]
            select.tap()
            topRow.tap()
            XCTAssertTrue(topRow.isSelected, label)
            Thread.sleep(forTimeInterval: 0.5)
            keepScreenshot("\(label)-1-selecting")
            select.tap()
            chooseCategory("所有图片")
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(label)-2-images")
            chooseCategory("所有视频")
            tab("传文件").tap()
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot("\(label)-3-transfer")
            keepRunningReceiver("\(label)-3-transfer-on")
            tab("媒体库").tap()
            app.buttons["library.brand"].tap()
            let done = app.buttons["about.done"]
            XCTAssertTrue(done.waitForExistence(timeout: 5), label)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(label)-4-about")
            done.tap()
            let motion = app.buttons["media.sample-motion.mp4"]
            scrollClear(motion)
            if label == "ax5" {
                // The rows must not show behind the bar or the categories.
                Thread.sleep(forTimeInterval: 1)
                keepScreenshot("\(label)-1-library-scrolled")
            }
            motion.tap()
            waitForPlayer()
            pausePlayback()
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(label)-5-player")
            app.buttons["player.options"].tap()
            let settingsDone = app.buttons["player.settingsDone"]
            // A sheet that does not open fails this size only; the next size
            // still runs.
            guard settingsDone.waitForExistence(timeout: 8) else {
                keepScreenshot("\(label)-6-options-missing")
                XCTFail("The 更多 sheet did not open at \(label)")
                continue
            }
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot("\(label)-6-options")
            let loop = app.buttons["player.abLoop"]
            // At the largest size only its first line shows in the half-open sheet.
            scrollClear(loop)
            loop.tap()
            let pointA = app.buttons["player.loopStart"]
            XCTAssertTrue(pointA.waitForExistence(timeout: 5), label)
            Thread.sleep(forTimeInterval: 1)
            pointA.tap()
            Thread.sleep(forTimeInterval: 0.5)
            keepScreenshot("\(label)-7-ab-loop")
            app.buttons["player.abDone"].tap()
            app.buttons["player.rate"].tap()
            // Every speed is still there when the row breaks in two.
            for rate in ["0.25×", "0.5×", "0.75×", "1×", "1.25×", "1.5×", "2×"] {
                XCTAssertTrue(app.buttons["player.rate.\(rate)"].waitForExistence(timeout: 5), "\(label) \(rate)")
            }
            keepScreenshot("\(label)-8-rates")
            app.buttons["player.rate"].tap()
            app.buttons["player.options"].tap()
            let guide = app.buttons["player.openGestureGuide"]
            revealByScrolling(guide)
            keepScreenshot("\(label)-6b-options-end")
            guide.tap()
            let guideDone = app.buttons["player.gestureGuide.done"]
            XCTAssertTrue(guideDone.waitForExistence(timeout: 5), label)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(label)-9-gestures")
            guideDone.tap()
            let capture = app.buttons["player.quickCapture"]
            XCTAssertTrue(capture.waitForExistence(timeout: 10), label)
            capture.tap()
            XCTAssertTrue(app.buttons["player.frame.savePhotos"].waitForExistence(timeout: 15), label)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(label)-10-frame")
            app.buttons["player.frame.done"].tap()
        }
    }

    /// The pages the test above does not open. The accessibility audit named
    /// texts in some of them that might be cut off when they grow.
    func testCaptureLargeTextPanels() {
        continueAfterFailure = true
        let sizes = [("ax2", "UICTContentSizeCategoryAccessibilityL"), ("ax5", "UICTContentSizeCategoryAccessibilityXXXL")]
        let topRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'media.'")).firstMatch
        func launch(_ label: String, _ size: String) {
            app.terminate()
            app.launchArguments = ["-prism-sample-media", "-UIPreferredContentSizeCategoryName", size] + Self.chinese
            app.launch()
            XCTAssertTrue(topRow.waitForExistence(timeout: 15), label)
        }
        for (label, size) in sizes {
            launch(label, size)
            let select = app.buttons["library.select"]
            select.tap()
            topRow.tap()
            app.buttons["selection.review"].tap()
            keepSheet("\(label)-11-review", closedBy: "selection.reviewDone")
            app.buttons["selection.move"].tap()
            app.buttons["move.newFolder"].tap()
            XCTAssertTrue(app.textFields["move.nameInput"].waitForExistence(timeout: 5), label)
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot("\(label)-12b-new-folder")
            goBack(from: "新建文件夹")
            keepSheet("\(label)-12-move", closedBy: "move.cancel")
            select.tap()

            tab("传文件").tap()
            let usb = app.buttons["transfer.usbHelp"]
            scrollClear(usb)
            usb.tap()
            XCTAssertTrue(app.buttons["transfer.usbHelpDone"].waitForExistence(timeout: 8), label)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(label)-13-usb")
            // Inside the half-open sheet, which a swipe from the middle of the
            // screen misses. The first drag opens it all the way.
            for _ in 0..<2 {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
                    .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
            }
            keepSheet("\(label)-13b-usb-end", closedBy: "transfer.usbHelpDone")

            tab("媒体库").tap()
            app.buttons["library.settings"].tap()
            app.buttons["语言"].tap()
            keepSheet("\(label)-14-languages", closedBy: "language.done")
            app.buttons["library.brand"].tap()
            let license = app.buttons["about.license.D-DIN-OFL"], font = "D-DIN 字体（SIL OFL 1.1）"
            revealByScrolling(license)
            keepScreenshot("\(label)-15-about-end")
            license.tap()
            XCTAssertTrue(app.navigationBars[font].waitForExistence(timeout: 8), label)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(label)-15b-license")
            goBack(from: font)
            app.buttons["about.done"].tap()

            app.buttons["所有图片"].tap()
            let photo = app.buttons["media.sample-still.png"]
            XCTAssertTrue(photo.waitForExistence(timeout: 8), label)
            photo.tap()
            keepSheet("\(label)-16-photo", closedBy: "photo.close")
            app.buttons["所有视频"].tap()
            let search = searchField, clear = app.buttons["清除搜索"]
            search.tap()
            search.typeText("zzz-no-match")
            XCTAssertTrue(clear.waitForExistence(timeout: 10), label)
            Thread.sleep(forTimeInterval: 0.5)
            keepScreenshot("\(label)-17-no-results")
            clear.tap()
        }
        // At the end, because the player does not run on an Intel Mac. In such
        // text the list has to scroll even to its second video.
        for (label, size) in sizes {
            launch(label, size)
            app.buttons["media.sample-portrait.mov"].tap()
            waitForPlayer()
            pausePlayback()
            app.buttons["player.options"].tap()
            let queue = app.buttons["player.queue"]
            scrollClear(queue)
            queue.tap()
            XCTAssertTrue(app.navigationBars["当前列表"].waitForExistence(timeout: 8), label)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(label)-18-current-list")
            checkCurrentVideoIsInSight("sample-portrait.mov")
        }
    }

    /// The library and the player held sideways (on an iPad, its landscape
    /// layout), kept for review.
    func testCaptureLandscape() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(app.buttons["media.sample-motion.mp4"].waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1.5)
        // The screen's own picture: on the iOS 26 Simulator an app's
        // screenshot of a landscape layout comes back turned and cut. The
        // screen's comes back whole, turned a quarter.
        keepScreenshot("land-1-library", screen: true)
        // Below each other, the bars, the categories and the sort menu left room
        // for one video and a half.
        checkHeaderEndsWithTheSearchField()
        // An iPad on its side goes on showing an iPhone app upright.
        let isWide = page.frame.width > page.frame.height
        XCTAssertTrue(isWide || Self.onIPad)
        if isWide { checkSortStandsBesideCategories() }
        selectEverything("land-1b-selecting", screen: true)
        // Sideways, a phone shows two rows, and four swipes did not bring the
        // fifth one up in the simulator: the player opens from the top row.
        let topRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'media.'")).firstMatch
        XCTAssertTrue(topRow.waitForExistence(timeout: 5))
        topRow.tap()
        waitForPlayer()
        pausePlayback()
        waitForFirstFrame()
        keepScreenshot("land-2-player", screen: true)
        app.buttons["player.options"].tap()
        let settingsDone = app.buttons["player.settingsDone"]
        XCTAssertTrue(settingsDone.waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 1.5)
        keepScreenshot("land-3-options", screen: true)
        settingsDone.tap()
        showControls()
        app.buttons["player.close"].tap()
        let images = app.buttons["所有图片"]
        XCTAssertTrue(images.waitForExistence(timeout: 8))
        images.tap()
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("land-4-images", screen: true)
        if UIDevice.current.userInterfaceIdiom == .phone, page.frame.height < 480 {
            XCTAssertEqual(app.buttons["media.sample-still.png"].frame.minX,
                           app.segmentedControls["library.category"].frame.minX, accuracy: 1)
        }
        app.buttons["所有视频"].tap()
        tab("传文件").tap()
        Thread.sleep(forTimeInterval: 1.5)
        keepScreenshot("land-5-transfer", screen: true)
        // The longest words the sort menu has, beside the categories: at the
        // usual text size and at the largest that keeps them in one row.
        for size in ["L", "XXXL"] {
            app.terminate()
            app.launchArguments = ["-prism-sample-media", "-AppleLanguages", "(es)", "-library.sort", "lastPlayedAt",
                                   "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory" + size]
            app.launch()
            XCTAssertTrue(app.buttons["library.sort"].waitForExistence(timeout: 15), size)
            // A phone starts an app upright and turns it afterwards.
            let end = Date(timeIntervalSinceNow: 5)
            while isWide, app.frame.width < app.frame.height, Date() < end { Thread.sleep(forTimeInterval: 0.2) }
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot("land-6-longest-\(size)", screen: true)
            if isWide { checkSortStandsBesideCategories(size) }
            checkHeaderEndsWithTheSearchField()
        }
    }

    /// From iPadOS 26 on, a drag of its corner makes any app's window smaller,
    /// and the system's buttons then stand in that window's top corner. Kept for
    /// reviewing layouts.
    func testCaptureSmallWindow() throws {
        continueAfterFailure = true
        let screen = app.frame
        guard #available(iOS 26.0, *), min(screen.width, screen.height) > 700 else {
            throw XCTSkip("Only an iPad's window has other sizes than the screen")
        }
        let motion = app.buttons["media.sample-motion.mp4"]
        XCTAssertTrue(motion.waitForExistence(timeout: 15))
        app.buttons["文件夹"].tap()
        let folder = "2026 年春天和家人一起旅行时拍的录像"
        createEmptyFolder(named: folder)
        app.buttons["所有视频"].tap()
        // The next test begins with the whole screen again, even if this one
        // stops halfway: that skips a `defer`.
        addTeardownBlock { self.dragWindowCorner(to: CGPoint(x: screen.maxX - 2, y: screen.maxY - 2)) }

        // An iPad mini's screen is narrower than the first of these.
        for (name, corner) in [("medium", CGPoint(x: 820, y: 1000)), ("small", CGPoint(x: 540, y: 900)),
                               ("least", CGPoint(x: 90, y: 260))] where corner.x < screen.width - 100 {
            dragWindowCorner(to: corner)
            let window = app.windows.firstMatch.frame
            XCTAssertLessThan(window.width, screen.width - 100, "\(name): the window did not get smaller")
            keepScreenshot("window-\(name)-1-library", screen: true)
            app.buttons["文件夹"].tap()
            let row = app.buttons["folder.\(folder)"]
            XCTAssertTrue(row.waitForExistence(timeout: 5), name)
            row.tap()
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot("window-\(name)-2-folder", screen: true)
            goBack(from: folder)
            tab("传文件").tap()
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("window-\(name)-3-transfer", screen: true)
            tab("媒体库").tap()
            app.buttons["所有图片"].tap()
            let photo = app.buttons["media.sample-still.png"]
            XCTAssertTrue(photo.waitForExistence(timeout: 5), name)
            photo.tap()
            let closePhoto = app.buttons["photo.close"]
            XCTAssertTrue(closePhoto.waitForExistence(timeout: 5), name)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("window-\(name)-4-photo", screen: true)
            closePhoto.tap()
            app.buttons["所有视频"].tap()
            searchField.tap()
            searchField.typeText("legacy")
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("window-\(name)-4b-search", screen: true)
            XCTAssertTrue(app.buttons["library.brand"].isHittable, "\(name): the search hides the bar")
            endSearch()

            let topRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'media.'")).firstMatch
            XCTAssertTrue(topRow.waitForExistence(timeout: 5), name)
            topRow.tap()
            waitForPlayer()
            pausePlayback()
            waitForFirstFrame()
            keepScreenshot("window-\(name)-5-player", screen: true)
            app.buttons["player.options"].tap()
            let lock = app.buttons["player.lock"]
            revealByScrolling(lock, in: app.windows.firstMatch)
            keepScreenshot("window-\(name)-6-options", screen: true)
            if name == "least" {
                try captureLockedPlayer(lock, as: "window-least-7-locked")
                return
            }
            app.buttons["player.settingsDone"].tap()
            showControls()
            // Behind the window's buttons it could be seen, but not tapped.
            app.buttons["player.close"].tap()
            XCTAssertTrue(app.buttons["所有视频"].waitForExistence(timeout: 8), "\(name): the player did not close")
        }
    }

    /// Locks the player and pictures the button to unlock it, which stands in
    /// the same corner as the window's own. The player stays locked: the button
    /// shows for three seconds, hardly enough here to look it up and tap it.
    private func captureLockedPlayer(_ lock: XCUIElement, as name: String) throws {
        lock.tap()
        XCTAssertTrue(lock.waitForNonExistence(timeout: 5))
        let unlock = app.buttons["player.unlock"]
        var seen: CGRect?
        for _ in 0..<3 where seen == nil {
            app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            seen = (try? unlock.snapshot())?.frame
        }
        keepScreenshot(name, screen: true)
        // The window's buttons end about 62 points from its left edge. An
        // element's frame counts from the app's corner.
        XCTAssertGreaterThan(try XCTUnwrap(seen, "No button to unlock").minX - app.frame.minX, 66)
    }

    /// Drags the grip at the bottom-right corner of the app's window.
    private func dragWindowCorner(to point: CGPoint) {
        let window = app.windows.firstMatch.frame
        let start = app.coordinate(withNormalizedOffset: .zero)
        let origin = app.frame.origin
        func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
            start.withOffset(CGVector(dx: x - origin.x, dy: y - origin.y))
        }
        at(window.maxX - 13, window.maxY - 13)
            .press(forDuration: 0.3, thenDragTo: at(point.x, point.y), withVelocity: .slow, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 2)
        let frames = XCTAttachment(string: "app \(app.frame), window \(app.windows.firstMatch.frame)")
        frames.name = "window after a drag to \(point)"
        frames.lifetime = .keepAlways
        add(frames)
    }

    /// An iPhone Duo open, and opened, half closed and closed during playback,
    /// kept for review. The other captures show it closed.
    func testCaptureFoldingPhone() throws {
        let topRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'media.'")).firstMatch
        XCTAssertTrue(topRow.waitForExistence(timeout: 15))
        let closedWidth = app.frame.width
        guard setHinge(.pi) else { throw XCTSkip("This device does not fold.") }
        defer { setHinge(0) }
        continueAfterFailure = true
        // The displays take a moment to change places. For two seconds the outer
        // one still shows the app, and then the inner one is black for a while.
        let opened = Date()
        var brightest = 0.0
        while brightest < 0.3, Date().timeIntervalSince(opened) < 30 {
            Thread.sleep(forTimeInterval: 0.5)
            if app.frame.width > closedWidth { brightest = brightness(of: app).brightest }
        }
        print("The inner display showed the app after \(Date().timeIntervalSince(opened)) seconds")
        XCTAssertGreaterThan(brightest, 0.3, "The inner display stayed black")
        XCTAssertGreaterThan(app.frame.width, closedWidth, "The phone did not open")
        keepScreenshot("open-1-library")
        checkHeaderEndsWithTheSearchField()
        app.buttons["library.select"].tap()
        topRow.tap()
        Thread.sleep(forTimeInterval: 0.5)
        keepScreenshot("open-2-selecting")
        app.buttons["library.select"].tap()
        app.buttons["library.toggleLayout"].tap()
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("open-3-grid")
        app.buttons["library.toggleLayout"].tap()
        tab("传文件").tap()
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("open-4-transfer")
        tab("媒体库").tap()
        XCTAssertTrue(searchField.waitForExistence(timeout: 3), "No search field after a change of tabs")
        app.buttons["library.brand"].tap()
        XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("open-5-about")
        app.buttons["about.done"].tap()

        topRow.tap()
        waitForPlayer()
        pausePlayback()
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("open-6-player")
        app.buttons["player.options"].tap()
        XCTAssertTrue(app.buttons["player.settingsDone"].waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 1.5)
        keepScreenshot("open-7-options")
        app.buttons["player.settingsDone"].tap()
        // The same video goes on, and its controls stay on the screen.
        for (name, angle) in [("open-8-closed", 0), ("open-9-half", Double.pi / 2), ("open-10-open-again", Double.pi)] {
            setHinge(angle)
            Thread.sleep(forTimeInterval: 3)
            showControls()
            keepScreenshot(name)
            let playPause = app.buttons["player.playPause"]
            XCTAssertTrue(app.frame.contains(playPause.frame), "\(name): \(playPause.frame) in \(app.frame)")
        }
        app.buttons["player.close"].tap()
        XCTAssertTrue(topRow.waitForExistence(timeout: 10))

        // Open it is wider than high, with its bars at the side. Turned, it is
        // higher than wide and they are at the top and the bottom.
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        Thread.sleep(forTimeInterval: 3)
        guard app.frame.height > app.frame.width else { return }
        keepScreenshot("open-11-upright-library")
        XCTAssertTrue(tabsAreBelow, "The tabs are not at the bottom")
        selectEverything("open-11b-upright-selecting")
        topRow.tap()
        waitForPlayer()
        pausePlayback()
        keepScreenshot("open-12-upright-player")
        let close = app.buttons["player.close"]
        tapControl(close) { !close.exists }

        // A picture, whose buttons stand in all four corners.
        app.buttons["所有图片"].tap()
        let photo = app.buttons["media.sample-still.png"]
        XCTAssertTrue(photo.waitForExistence(timeout: 5))
        photo.tap()
        let delete = app.buttons["photo.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        // The buttons were at their new places, and the app's frame kept the one
        // from before the turn.
        let sides = [app.frame.width, app.frame.height].sorted()
        for (name, orientation) in [("open-13-upright-photo", UIDeviceOrientation.landscapeLeft), ("open-14-photo", .portrait)] {
            XCUIDevice.shared.orientation = orientation
            Thread.sleep(forTimeInterval: 3)
            keepScreenshot(name)
            let isUpright = orientation == .landscapeLeft
            let page = CGRect(x: 0, y: 0, width: sides[isUpright ? 0 : 1], height: sides[isUpright ? 1 : 0])
            XCTAssertTrue(page.contains(delete.frame), "\(name): \(delete.frame) in \(page)")
        }
        delete.tap()
        let question = app.alerts["删除 1 个文件？"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("open-15-delete-photo")
        question.buttons["取消"].firstMatch.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        app.buttons["photo.close"].tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 5))
    }

    /// The search field goes away while a list scrolls, and stands above it when
    /// the list is at its top. On an iPhone Duo with iOS 27.3 it was missing
    /// from the start, and again after a change of tabs; on an iPad with 27.0
    /// after a change of tabs.
    func testTheSearchFieldStandsAboveEveryList() {
        let topRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'media.'")).firstMatch
        XCTAssertTrue(topRow.waitForExistence(timeout: 15))
        continueAfterFailure = true
        var count = 0
        func check(_ place: String) {
            count += 1
            let isThere = searchField.waitForExistence(timeout: 3) && searchField.isHittable
            Thread.sleep(forTimeInterval: 0.5)
            keepScreenshot("search-\(count)-\(place)")
            guard !isThere else { return }
            topRow.swipeDown()
            XCTFail("No search field: \(place). After pulling the list down: \(searchField.exists)")
        }
        check("launch")
        for _ in 1...2 {
            app.buttons["library.toggleLayout"].tap()
            Thread.sleep(forTimeInterval: 0.5)
            check(app.scrollViews["library.videoGrid"].exists ? "grid" : "list")
        }
        app.buttons["所有图片"].tap()
        check("images")
        app.buttons["文件夹"].tap()
        check("folders")
        app.buttons["所有视频"].tap()
        check("videos")
        tab("传文件").tap()
        XCTAssertTrue(app.switches["transfer.toggle"].firstMatch.waitForExistence(timeout: 5))
        tab("媒体库").tap()
        check("tab")
        app.buttons["library.brand"].tap()
        XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5))
        app.buttons["about.done"].tap()
        check("sheet")
        topRow.tap()
        waitForPlayer()
        let close = app.buttons["player.close"]
        tapControl(close) { !close.exists }
        check("player")
    }

    /// The field makes room for the files while they scroll by, and is back once
    /// the list is at its top. In the largest text the five samples are longer
    /// than a phone's screen.
    func testTheSearchFieldMakesRoomWhileTheListScrolls() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "An iPad shows all the files at once.")
        if #available(iOS 27.2, *) {} else if #available(iOS 27.0, *) {
            throw XCTSkip("There the field always stays.")
        }
        app.terminate()
        app.launchArguments = ["-prism-sample-media", "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXXXL"] + Self.chinese
        app.launch()
        let topRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'media.'")).firstMatch
        XCTAssertTrue(topRow.waitForExistence(timeout: 15))
        XCTAssertTrue(searchField.waitForExistence(timeout: 3) && searchField.isHittable, "No search field at first")
        Thread.sleep(forTimeInterval: 1)
        // The titles stand below the field, and move up when it is gone.
        let categories = app.segmentedControls["library.category"]
        let below = categories.frame.minY

        for round in 1...2 {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("room-\(round)-scrolled")
            XCTAssertLessThan(categories.frame.minY, below - 20, "The field stayed, round \(round)")
            for _ in 0..<4 where categories.frame.minY < below - 1 { app.swipeDown() }
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("room-\(round)-top")
            XCTAssertEqual(categories.frame.minY, below, accuracy: 1, "Round \(round)")
            XCTAssertTrue(searchField.isHittable, "No search field after scrolling back, round \(round)")
        }
    }

    /// The page keeps its files until it has those of the category chosen above
    /// them. Each category still begins at its top, however far down the last
    /// one was, and with the search field above it: on iOS 18 a grid did not
    /// bring that back.
    func testACategoryBeginsAtItsTop() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "An iPad shows all the files at once.")
        continueAfterFailure = true
        app.terminate()
        app.launchArguments = ["-prism-sample-media", "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXL"] + Self.chinese
        app.launch()
        // Not a file by its name: the last ones are made when they come into sight.
        let topRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'media.'")).firstMatch
        XCTAssertTrue(topRow.waitForExistence(timeout: 15))
        let layout = app.buttons["library.toggleLayout"], grid = app.scrollViews["library.videoGrid"]
        if grid.exists { layout.tap() }
        let categories = app.segmentedControls["library.category"]
        var round = 0
        func scrollAndChoose(_ name: String, _ unit: String) {
            round += 1
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("top-\(round)-before")
            chooseCategory(name)
            let count = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", unit)).firstMatch
            XCTAssertTrue(count.waitForExistence(timeout: 5), "\(name), round \(round)")
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("top-\(round)-\(name)")
            XCTAssertGreaterThan(count.frame.minY, categories.frame.maxY - 1, "\(name), round \(round)")
            XCTAssertLessThan(count.frame.minY, categories.frame.maxY + 40, "\(name), round \(round)")
            XCTAssertTrue(searchField.exists && searchField.isHittable, "No search field: \(name), round \(round)")
        }
        scrollAndChoose("文件夹", "个文件")
        scrollAndChoose("所有视频", "个视频")
        scrollAndChoose("文件夹", "个文件")
        scrollAndChoose("所有图片", "张图片")
        scrollAndChoose("所有视频", "个视频")
        layout.tap()
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        scrollAndChoose("文件夹", "个文件")
        scrollAndChoose("所有视频", "个视频")
        XCTAssertTrue(grid.exists)
        layout.tap()

        // What is chosen among the larger choices counts as well.
        categories.buttons["文件夹"].press(forDuration: 1.5)
        let larger = app.popovers.buttons["所有图片"]
        if larger.waitForExistence(timeout: 3) {
            keepScreenshot("top-larger-choices")
            larger.tap()
        } else {
            chooseCategory("所有图片")
        }
        XCTAssertTrue(app.buttons["media.sample-still.png"].waitForExistence(timeout: 5))
        XCTAssertTrue(categories.buttons["所有图片"].isSelected)
        XCTAssertTrue(app.popovers.firstMatch.waitForNonExistence(timeout: 5))

        // The field stands above a category without files as well.
        app.buttons["library.select"].tap()
        app.buttons["selection.all"].tap()
        app.buttons["selection.delete"].tap()
        answerDeletion("删除 1 个文件？", with: "删除")
        let empty = app.staticTexts["还没有图片"]
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
        scrollAndChoose("所有视频", "个视频")
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        chooseCategory("所有图片")
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("top-empty")
        XCTAssertTrue(searchField.exists && searchField.isHittable, "No search field above a category without files")
        // A swipe takes it away from there too. This time a grid comes next.
        chooseCategory("所有视频")
        XCTAssertTrue(layout.waitForExistence(timeout: 5))
        layout.tap()
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        chooseCategory("所有图片")
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        scrollAndChoose("所有视频", "个视频")
        XCTAssertTrue(grid.exists)
    }

    /// From iOS 26 on the system shows the choices larger, in a bubble, when a
    /// finger stays on one of them and the text is at an accessibility size. On
    /// a busy machine a tap is long enough for that.
    private func chooseCategory(_ name: String) {
        app.segmentedControls["library.category"].buttons[name].tap()
        let larger = app.popovers.buttons[name]
        if larger.waitForExistence(timeout: 1) { larger.tap() }
    }

    /// Bars and sheets that the main capture does not reach, kept for checking
    /// that they use the app's surfaces rather than the system's grey lists.
    func testCaptureSecondaryScreens() {
        let motion = app.buttons["media.sample-motion.mp4"]
        XCTAssertTrue(motion.waitForExistence(timeout: 15))
        // Only an iPad and an iPhone Duo have their tabs elsewhere.
        let tabsMakeRoom = tabsAreBelow
        XCTAssertTrue(tabsMakeRoom || UIDevice.current.userInterfaceIdiom == .pad || setHinge(0))
        app.buttons["library.select"].tap()
        // The two at the top: on a small screen the bar for the selection covers
        // the last row, and a tap meant for it lands on "全选".
        app.buttons["media.sample-rotated.mov"].tap()
        app.buttons["media.sample-portrait.mov"].tap()
        let review = app.buttons["selection.review"]
        XCTAssertEqual(review.label, "已选 2 项")
        Thread.sleep(forTimeInterval: 0.5)
        keepScreenshot("08-library-selecting")
        XCTAssertFalse(tabsAreBelow, "Two bars, one above the other")

        review.tap()
        let reviewDone = app.buttons["selection.reviewDone"]
        XCTAssertTrue(reviewDone.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("09-selection-review")
        reviewDone.tap()
        XCTAssertTrue(review.waitForExistence(timeout: 5))

        app.buttons["selection.move"].tap()
        let move = app.navigationBars["移动到文件夹"]
        XCTAssertTrue(move.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("10-move-destination")
        move.buttons["取消"].tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: move)
        waitForExpectations(timeout: 5)
        app.buttons["library.select"].tap()
        XCTAssertTrue(app.buttons["library.import"].waitForExistence(timeout: 5))
        if tabsMakeRoom { waitForTabs(below: true, "after the selection") }

        tab("传文件").tap()
        app.buttons["transfer.usbHelp"].tap()
        let usb = app.navigationBars["USB 传文件"]
        XCTAssertTrue(usb.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("11-usb-help")
        usb.buttons["完成"].tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: usb)
        waitForExpectations(timeout: 5)
        tab("媒体库").tap()

        app.buttons["所有图片"].tap()
        let photo = app.buttons["media.sample-still.png"]
        XCTAssertTrue(photo.waitForExistence(timeout: 5))
        photo.tap()
        let closePhoto = app.buttons["photo.close"]
        XCTAssertTrue(closePhoto.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("14-photo-viewer")
        closePhoto.tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 5))
        app.buttons["所有视频"].tap()

        let search = searchField
        search.tap()
        search.typeText("zzz-no-match")
        let clear = app.buttons["清除搜索"]
        XCTAssertTrue(clear.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.5)
        keepScreenshot("15-no-results")
        clear.tap()
        XCTAssertTrue(motion.waitForExistence(timeout: 10))

        // The player comes last, as in testCaptureMainScreens.
        XCTAssertTrue(motion.waitForExistence(timeout: 5))
        motion.tap()
        waitForPlayer()
        pausePlayback()
        app.buttons["player.options"].tap()
        let queue = app.buttons["player.queue"]
        XCTAssertTrue(queue.waitForExistence(timeout: 5))
        queue.tap()
        XCTAssertTrue(app.navigationBars["当前列表"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("13-current-list")
        // The last of five. One scroll left it below the half-open sheet.
        checkCurrentVideoIsInSight("sample-motion.mp4")
        goBack(from: "当前列表")
        // Back on the sheet's first page; the guide's row is at its end.
        XCTAssertTrue(queue.waitForExistence(timeout: 5))
        let entry = app.buttons["player.openGestureGuide"]
        revealByScrolling(entry)
        entry.tap()
        XCTAssertTrue(app.navigationBars["操作手势"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("12-gesture-guide")
        app.buttons["player.gestureGuide.done"].tap()
    }

    func testAccessibilityOfMainScreens() {
        auditsPages = true
        testCaptureMainScreens()
        XCTAssertEqual(smallButtons, [])
    }

    func testAccessibilityOfSecondaryScreens() {
        auditsPages = true
        testCaptureSecondaryScreens()
        XCTAssertEqual(smallButtons, [])
    }

    /// What the other two do not open.
    func testAccessibilityOfPanels() {
        auditsPages = true
        tab("传文件").tap()
        keepRunningReceiver("30-transfer-on")
        tab("媒体库").tap()
        app.buttons["library.settings"].tap()
        app.buttons["语言"].tap()
        keepSheet("31-languages", closedBy: "language.done")

        openVideo("sample-motion.mp4")
        pausePlayback()
        waitForFirstFrame()
        let frame = app.staticTexts["player.frameNumber"]
        XCTAssertTrue(frame.waitForExistence(timeout: 5))
        let shown = frame.label
        app.buttons["player.rate"].tap()
        XCTAssertTrue(app.buttons["player.rate.2×"].waitForExistence(timeout: 5))
        keepScreenshot("32-rates")
        app.buttons["player.rate"].tap()
        waitForFirstFrame()
        // The audit goes through the text sizes, and the film must stand where
        // it stood.
        XCTAssertEqual(frame.label, shown)
        app.buttons["player.quickCapture"].tap()
        keepSheet("33-frame", closedBy: "player.frame.done")
        let loop = app.buttons["player.abLoop"], start = app.buttons["player.loopStart"]
        tapControl(app.buttons["player.options"]) { loop.exists }
        loop.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        keepSheet("34-interval", closedBy: "player.abDone")
        let lock = app.buttons["player.lock"]
        tapControl(app.buttons["player.options"]) { loop.exists }
        revealByScrolling(lock)
        lock.tap()
        let unlock = app.buttons["player.unlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))
        keepScreenshot("35-locked")
        // The notice, for the two seconds it shows, stands below the button.
        if let notice = (try? app.staticTexts["player.notice"].snapshot())?.frame,
           let button = (try? unlock.snapshot())?.frame {
            XCTAssertGreaterThanOrEqual(notice.minY, button.maxY)
        }
        XCTAssertEqual(smallButtons, [])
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
        XCTAssertTrue(tab("媒体库").waitForExistence(timeout: 5))
        app.buttons["文件夹"].tap()
        let folder = "UITest-Language-" + UUID().uuidString
        createEmptyFolder(named: folder)
        chooseLanguage("language.en", pickerTitle: "Language")
        XCTAssertTrue(tab("Library").waitForExistence(timeout: 10))
        XCTAssertTrue(tab("Transfer").exists)
        XCTAssertTrue(app.buttons["Videos"].waitForExistence(timeout: 5))
        keepScreenshot("language-live-en")

        // Arabic also turns the layout right to left.
        chooseLanguage("language.ar", pickerTitle: "اللغة")
        XCTAssertTrue(tab("المكتبة").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("language-live-ar")
        checkInterfaceStarts(atTheRight: true, tabs: "المكتبة", "النقل")
        // The unit of a size changes too: Foundation keeps the launch language's.
        let film = app.buttons.matching(identifier: "media.sample-legacy.avi").firstMatch
        XCTAssertTrue(film.exists)
        XCTAssertFalse(film.label.contains("KB"), film.label)
        tab("النقل").tap()
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("language-live-ar-transfer")
        tab("المكتبة").tap()
        // The symbol stays while the field is used, and after it.
        searchField.tap()
        searchField.typeText("legacy")
        XCTAssertTrue(app.buttons["media.sample-motion.mp4"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(searchField.images["magnifyingglass"].exists, searchField.debugDescription)
        keepScreenshot("language-live-ar-search")
        endSearch()
        checkInterfaceStarts(atTheRight: true, tabs: "المكتبة", "النقل")
        // The page of a folder has a search field of its own. Deleting the folder
        // leads back from it.
        app.buttons["المجلدات"].tap()
        XCTAssertTrue(app.buttons["folder.\(folder)"].waitForExistence(timeout: 5))
        app.buttons["folder.\(folder)"].tap()
        XCTAssertTrue(app.navigationBars[folder].waitForExistence(timeout: 5))
        // Before iOS 27 the field of a page that was just opened is out of sight
        // until the list is pulled down, which may be much later.
        Thread.sleep(forTimeInterval: 4)
        if !(searchField.exists && searchField.isHittable) { app.swipeDown() }
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("language-live-ar-folder")
        checkSearchSymbol(atTheRight: true, folder)
        app.buttons["library.settings"].tap()
        app.buttons["folder.deleteCurrent"].tap()
        // Not by its title: in Arabic the system sets marks around the name that
        // keep its letters in order.
        let question = app.alerts.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertTrue(question.label.contains(folder), question.label)
        question.buttons["حذف المجلد"].firstMatch.tap()
        XCTAssertTrue(app.buttons["library.brand"].waitForExistence(timeout: 10))
        app.buttons["library.brand"].tap()
        XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("language-live-ar-about")
        app.buttons["about.done"].tap()

        chooseLanguage("language.system", pickerTitle: "语言")
        XCTAssertTrue(tab("媒体库").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["所有视频"].waitForExistence(timeout: 5))
        checkInterfaceStarts(atTheRight: false, tabs: "媒体库", "传文件")

        // And the other way round, from an app that opened in Arabic.
        app.terminate()
        app.launchArguments = ["-prism-sample-media", "-AppleLanguages", "(ar)"]
        app.launch()
        XCTAssertTrue(tab("المكتبة").waitForExistence(timeout: 15))
        checkInterfaceStarts(atTheRight: true, tabs: "المكتبة", "النقل")
        chooseLanguage("language.en", pickerTitle: "Language")
        XCTAssertTrue(tab("Library").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("language-live-en-after-ar")
        checkInterfaceStarts(atTheRight: false, tabs: "Library", "Transfer")
        XCTAssertTrue(film.label.contains("KB"), film.label)
        // The choice is kept, and the other tests launch with their own.
        chooseLanguage("language.system", pickerTitle: "اللغة")
        XCTAssertTrue(tab("المكتبة").waitForExistence(timeout: 10))
    }

    /// A search takes the place of the bar until it is left. An iPad has no
    /// button that leaves it from iPadOS 26 on: there the bar stays, and can be
    /// used.
    func testTheBarIsThereAfterASearch() {
        continueAfterFailure = true
        var barStays = false
        if #available(iOS 26.0, *) { barStays = UIDevice.current.userInterfaceIdiom == .pad }
        let film = app.buttons["media.sample-motion.mp4"], found = app.buttons["media.sample-legacy.avi"]
        XCTAssertTrue(film.waitForExistence(timeout: 15))
        func checkBar(_ step: String, isThere: Bool) {
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("bar-\(step)")
            let brand = app.buttons["library.brand"]
            XCTAssertEqual(brand.exists && brand.isHittable, isThere, "\(step): \(app.debugDescription)")
        }
        searchField.tap()
        checkBar("1-no-words", isThere: barStays)
        searchField.typeText("legacy")
        XCTAssertTrue(film.waitForNonExistence(timeout: 5))
        checkBar("2-words", isThere: barStays)
        if barStays {
            let select = app.buttons["library.select"]
            select.tap()
            found.tap()
            XCTAssertEqual(app.buttons["selection.review"].label, "已选 1 项")
            checkBar("3-selecting", isThere: true)
            select.tap()
            tab("传文件").tap()
            XCTAssertTrue(app.switches["transfer.toggle"].firstMatch.waitForExistence(timeout: 5))
            tab("媒体库").tap()
            XCTAssertTrue(found.waitForExistence(timeout: 5))
            checkBar("4-other-tab", isThere: true)
            XCTAssertFalse(film.exists)
        }
        endSearch()
        checkBar("5-left", isThere: true)
        XCTAssertTrue(film.exists)
        XCTAssertTrue(tab("媒体库").isHittable)

        // "清除搜索" deletes the words. The search goes on.
        searchField.tap()
        searchField.typeText("zzz-no-match")
        let clear = app.buttons["清除搜索"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        clear.tap()
        XCTAssertTrue(film.waitForExistence(timeout: 5))
        checkBar("6-own-button", isThere: barStays)
        endSearch()
        checkBar("7-left-again", isThere: true)
        XCTAssertTrue(tab("媒体库").isHittable)
        guard barStays else { return }
        // A small bar is left of the keyboard. The page goes on below it.
        func colour(at y: CGFloat) -> Double {
            lightestColour(in: CGRect(x: app.frame.width * 0.4, y: y, width: 4, height: 4)).blue
        }
        XCTAssertEqual(colour(at: app.frame.maxY - 12), colour(at: app.frame.height * 0.7), accuracy: 0.01)
    }

    /// Leaves a search by the button beside its field, which has another name on
    /// every system. An iPad has none from iPadOS 26 on: there the words are
    /// deleted, and the last key of its keyboard puts that away.
    private func endSearch() {
        // On an iPad the frames of a snapshot begin elsewhere than those of the
        // elements, so the way from the field to the button is what counts. From
        // iPadOS 26 on they may also be of the size inside the enlarged window.
        func frames(_ type: XCUIElement.ElementType, in element: XCUIElementSnapshot) -> [CGRect] {
            (element.elementType == type ? [element.frame] : []) + element.children.flatMap { frames(type, in: $0) }
        }
        let everything = try? app.snapshot()
        let field = everything.flatMap { frames(.searchField, in: $0).first } ?? .zero
        let beside = everything.map { frames(.button, in: $0) }?.first {
            abs($0.midY - field.midY) < 12 && ($0.midX < field.minX || $0.midX > field.maxX)
        }
        if let button = beside {
            let scale = searchField.frame.width / field.width
            searchField.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: (button.midX - field.minX) * scale, dy: (button.midY - field.minY) * scale)).tap()
        } else if UIDevice.current.userInterfaceIdiom == .pad {
            let delete = searchField.buttons.firstMatch, keyboard = app.keyboards.firstMatch
            if delete.exists { delete.tap() }
            if keyboard.waitForExistence(timeout: 3) {
                let keys = keyboard.buttons
                keys.element(boundBy: keys.count - 1).tap()
            }
        } else {
            return XCTFail("No button beside the search field: \(app.debugDescription)")
        }
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
    }

    /// The bars, and the symbol in the search field, are laid out from the side
    /// the language starts from.
    private func checkInterfaceStarts(atTheRight: Bool, tabs first: String, _ second: String) {
        checkSearchSymbol(atTheRight: atTheRight, first)
        XCTAssertEqual(app.buttons["library.brand"].frame.midX > app.buttons["library.import"].frame.midX, atTheRight, first)
        XCTAssertEqual(tab(first).frame.midX > tab(second).frame.midX, atTheRight, first)
    }

    private func checkSearchSymbol(atTheRight: Bool, _ page: String) {
        let field = searchField, symbol = field.images["magnifyingglass"]
        XCTAssertTrue(symbol.waitForExistence(timeout: 5), "\(page): \(field.debugDescription)")
        guard symbol.exists else { return }
        XCTAssertTrue(field.frame.contains(symbol.frame), "\(page): \(field.debugDescription)")
        XCTAssertEqual(symbol.frame.midX > field.frame.midX, atTheRight, page)
    }

    /// What a new installation shows, in the languages with the longest texts
    /// and at large text sizes.
    func testCaptureFirstScreen() {
        continueAfterFailure = true
        let sizes = ["xxxl": "UICTContentSizeCategoryXXXL", "ax5": "UICTContentSizeCategoryAccessibilityXXXL"]
        // Russian and Arabic have the longest names for the three categories,
        // French the longest word for "选择" in the bar.
        for name in ["zh-Hans", "en", "de", "fr", "es", "ru", "hi", "fr.xxxl", "ru.xxxl", "ar.xxxl", "ar.ax5", "zh-Hans.ax5"] {
            let parts = name.components(separatedBy: ".")
            let size = parts.count > 1 ? sizes[parts[1]] : nil
            app.terminate()
            app.launchArguments = ["-prism-empty-library", "-AppleLanguages", "(\(parts[0]))"]
                + (size.map { ["-UIPreferredContentSizeCategoryName", $0] } ?? [])
            app.launch()
            let links = [app.buttons["library.emptyFiles"], app.buttons["library.emptyComputer"]]
            XCTAssertTrue(links[0].waitForExistence(timeout: 15), name)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("first-\(name)")
            checkSearchFieldShowsItsPrompt(name)
            // There is nothing to select. The word was white all the same.
            let select = app.buttons["library.select"]
            XCTAssertFalse(select.isEnabled, name)
            XCTAssertLessThan(brightness(of: select).brightest, 0.7, "\(name): the button looks as if it did something")
            if size == nil {
                for link in links {
                    XCTAssertLessThan(link.frame.height, 30, "\(name): “\(link.label)” takes two lines")
                }
            } else {
                // Longer than the screen, the page scrolls to its last link.
                app.swipeUp()
                XCTAssertTrue(links[1].isHittable, "\(name): “\(links[1].label)” is out of reach")
            }
        }
    }

    /// The main screens in the other sixteen languages, launched the way iOS
    /// Settings starts the app in a chosen language, kept for reviewing layouts.
    func testCaptureLanguages() {
        // One language that fails to load must not lose the others' screenshots.
        continueAfterFailure = true
        let tabs = [
            "en": ("Library", "Transfer"), "zh-Hant": ("媒體庫", "傳檔案"), "ja": ("ライブラリ", "転送"),
            "de": ("Mediathek", "Übertragen"), "ru": ("Медиатека", "Передача"), "ar": ("المكتبة", "النقل"),
            "hi": ("लाइब्रेरी", "ट्रांसफ़र"), "th": ("คลัง", "ถ่ายโอน"), "vi": ("Thư viện", "Truyền"),
            "tr": ("Arşiv", "Aktar"), "it": ("Libreria", "Trasferisci"), "fr": ("Bibliothèque", "Transférer"),
            "es": ("Biblioteca", "Transferir"), "pt-BR": ("Biblioteca", "Transferir"), "ko": ("보관함", "전송"),
            "id": ("Pustaka", "Transfer"),
        ]
        var fieldHeights = [String: CGFloat]()
        for code in ["en", "zh-Hant", "ja", "de", "ru", "ar", "hi", "th", "vi", "tr", "it", "fr", "es", "pt-BR", "ko", "id"] {
            let (library, transfer) = tabs[code]!
            app.terminate()
            app.launchArguments = ["-prism-sample-media", "-AppleLanguages", "(\(code))"]
            app.launch()
            XCTAssertTrue(tab(library).waitForExistence(timeout: 15), code)
            XCTAssertTrue(app.buttons["media.sample-motion.mp4"].waitForExistence(timeout: 15), code)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(code)-1-library")
            fieldHeights[code] = searchField.frame.height
            checkSearchFieldShowsItsPrompt(code)
            selectEverything("\(code)-1b-selecting")
            tab(transfer).tap()
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot("\(code)-2-transfer")
            // The free space and the time left are the longest pair of texts
            // in Italian and Russian.
            if ["it", "ru", "ar"].contains(code) { keepRunningReceiver("\(code)-2-transfer-on") }
            tab(library).tap()
            app.buttons["library.brand"].tap()
            XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5), code)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(code)-3-about")
            if code == "de", app.frame.width < 420 {
                // The address stands under its title. Up to iOS 18 the row was
                // only as high as one with a single line.
                // It opens Mail: a link on iOS 27.3, a button before.
                let address = app.descendants(matching: .any)["about.email"].firstMatch
                XCTAssertGreaterThan(address.frame.height, 55, "The two lines touch the row's edges")
            }
            app.buttons["about.done"].tap()
        }
        // Six languages are drawn in the system font, which once made their
        // search field half as high again.
        let heights = fieldHeights.values.sorted()
        XCTAssertLessThan((heights.last ?? 0) - (heights.first ?? 0), 3,
                          "The search field's height depends on the language: \(fieldHeights)")
    }

    /// The player and its 更多 sheet in languages with longer texts, another
    /// script or the other direction, kept for reviewing layouts.
    func testCapturePlayerLanguages() {
        continueAfterFailure = true
        for code in ["ar", "es", "pt-BR", "ru", "vi"] {
            app.terminate()
            app.launchArguments = ["-prism-sample-media", "-AppleLanguages", "(\(code))"]
            app.launch()
            let motion = app.buttons["media.sample-motion.mp4"]
            XCTAssertTrue(motion.waitForExistence(timeout: 15), code)
            motion.tap()
            waitForPlayer()
            // This button stands beside the timeline only while the video is
            // paused, whatever the play button's name in this language.
            let capture = app.buttons["player.quickCapture"]
            if !capture.exists { tapControl(app.buttons["player.playPause"]) { capture.exists } }
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(code)-4-player")
            app.buttons["player.options"].tap()
            let holdSpeed = app.buttons["player.holdSpeed"]
            guard holdSpeed.waitForExistence(timeout: 8) else {
                keepScreenshot("\(code)-5-options-missing")
                XCTFail("The 更多 sheet did not open in \(code)")
                continue
            }
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot("\(code)-5-options")
            holdSpeed.tap()
            let double = app.buttons["2×"].firstMatch
            XCTAssertTrue(double.waitForExistence(timeout: 5), code)
            Thread.sleep(forTimeInterval: 0.5)
            keepScreenshot("\(code)-5-options-menu")
            double.tap()
            revealByScrolling(app.buttons["player.openGestureGuide"])
            keepScreenshot("\(code)-5b-options-end")
        }
    }

    /// The other sheets in languages with long words, written from right to
    /// left or in tall letters. Kept for reviewing layouts.
    func testCaptureSecondaryLanguages() {
        continueAfterFailure = true
        for code in ["de", "fr", "ru", "ar", "th"] {
            app.terminate()
            app.launchArguments = ["-prism-sample-media", "-AppleLanguages", "(\(code))"]
            app.launch()
            let rotated = app.buttons["media.sample-rotated.mov"], select = app.buttons["library.select"]
            XCTAssertTrue(rotated.waitForExistence(timeout: 15), code)
            select.tap()
            rotated.tap()
            app.buttons["media.sample-portrait.mov"].tap()
            app.buttons["selection.review"].tap()
            keepSheet("\(code)-6-review", closedBy: "selection.reviewDone")
            app.buttons["selection.move"].tap()
            app.buttons["move.newFolder"].tap()
            let folderName = app.textFields["move.nameInput"]
            XCTAssertTrue(folderName.waitForExistence(timeout: 5), code)
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot("\(code)-7b-new-folder")
            goBack(in: app.navigationBars.containing(.button, identifier: "move.create").firstMatch)
            XCTAssertTrue(folderName.waitForNonExistence(timeout: 5), code)
            keepSheet("\(code)-7-move", closedBy: "move.cancel")
            select.tap()

            // The tabs made room for the selection's bar and come back first.
            let transfer = app.tabBars.buttons.element(boundBy: 1)
            XCTAssertTrue(transfer.waitForExistence(timeout: 5), code)
            transfer.tap()
            app.buttons["transfer.usbHelp"].tap()
            keepSheet("\(code)-8-usb", closedBy: "transfer.usbHelpDone")
            app.tabBars.buttons.element(boundBy: 0).tap()

            rotated.tap()
            waitForPlayer()
            let capture = app.buttons["player.quickCapture"]
            if !capture.exists { tapControl(app.buttons["player.playPause"]) { capture.exists } }
            capture.tap()
            keepSheet("\(code)-9-frame", closedBy: "player.frame.done")

            let options = app.buttons["player.options"], loop = app.buttons["player.abLoop"]
            tapControl(options) { loop.exists }
            loop.tap()
            let start = app.buttons["player.loopStart"]
            XCTAssertTrue(start.waitForExistence(timeout: 5), code)
            start.tap()
            keepSheet("\(code)-10-interval", closedBy: "player.abDone")

            let guide = app.buttons["player.openGestureGuide"]
            tapControl(options) { loop.exists }
            revealByScrolling(guide)
            guide.tap()
            XCTAssertTrue(app.buttons["player.gestureGuide.done"].waitForExistence(timeout: 5), code)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(code)-11-guide")
            app.swipeUp()
            keepSheet("\(code)-11b-guide", closedBy: "player.gestureGuide.done")

            // The last one: its way back has another name in every language.
            let queue = app.buttons["player.queue"]
            tapControl(options) { queue.exists }
            queue.tap()
            XCTAssertTrue(queue.waitForNonExistence(timeout: 5), code)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("\(code)-12-list")
        }
    }

    /// What shows only while a finger is down: the time while it moves across
    /// the picture, the speed while it rests there, and the time while it drags
    /// the timeline, on the bar and well above it. Last, the button after two
    /// fingers have made the picture larger. Kept for reviewing layouts.
    func testCaptureUnderAFinger() {
        continueAfterFailure = true
        func at(_ element: XCUIElement, _ x: Double, _ y: Double) -> XCUICoordinate {
            element.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
        }
        for code in ["zh-Hans", "fr", "ru", "ar"] {
            app.terminate()
            app.launchArguments = ["-prism-sample-media", "-AppleLanguages", "(\(code))"]
            app.launch()
            let motion = app.buttons["media.sample-motion.mp4"]
            XCTAssertTrue(motion.waitForExistence(timeout: 15), code)
            motion.tap()
            waitForPlayer()
            let capture = app.buttons["player.quickCapture"]
            if !capture.exists { tapControl(app.buttons["player.playPause"]) { capture.exists } }
            let video = app.descendants(matching: .any)["player.video"]
            let timeline = app.descendants(matching: .any)["player.timeline"]
            rewindToStart()
            keepScreenshots("\(code)-13-swipe") {
                at(video, 0.35, 0.43).press(forDuration: 0.05, thenDragTo: at(video, 0.6, 0.43),
                                            withVelocity: .slow, thenHoldForDuration: 2)
            }
            rewindToStart()
            keepScreenshots("\(code)-14-hold") { at(video, 0.5, 0.43).press(forDuration: 2) }
            rewindToStart()
            keepScreenshots("\(code)-15-scrub") {
                at(timeline, 0.1, 0.5).press(forDuration: 0.05, thenDragTo: at(timeline, 0.4, 0.5),
                                             withVelocity: .slow, thenHoldForDuration: 2)
            }
            keepScreenshots("\(code)-16-fine") {
                at(timeline, 0.4, 0.5).press(forDuration: 0.05, thenDragTo: at(timeline, 0.6, 0.5).withOffset(CGVector(dx: 0, dy: -180)),
                                             withVelocity: .slow, thenHoldForDuration: 2)
            }
            video.pinch(withScale: 2.5, velocity: 2)
            XCTAssertTrue(app.buttons["player.resetZoom"].waitForExistence(timeout: 5), code)
            Thread.sleep(forTimeInterval: 0.5)
            keepScreenshot("\(code)-17-zoomed")
        }
    }

    /// An iPhone shown larger (Display Zoom) gives a page 320 points, less than
    /// any screen by itself, and a window on an iPad can be as narrow. Kept for
    /// reviewing layouts, in the languages with the longest texts.
    func testCaptureNarrowPage() {
        continueAfterFailure = true
        for code in ["zh-Hans", "de", "es", "ru"] {
            app.terminate()
            app.launchArguments = ["-prism-sample-media", "-prism-narrow-window", "-AppleLanguages", "(\(code))"]
            app.launch()
            let rotated = app.buttons["media.sample-rotated.mov"]
            XCTAssertTrue(rotated.waitForExistence(timeout: 15), code)
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot("narrow-\(code)-1-library", screen: true)
            XCTAssertEqual(searchField.frame.maxX, 304, accuracy: 1, "\(code): the page is not 320 points wide")
            selectEverything("narrow-\(code)-2-selecting", screen: true)
            app.tabBars.buttons.element(boundBy: 1).tap()
            Thread.sleep(forTimeInterval: 1)
            keepRunningReceiver("narrow-\(code)-3-transfer")
            app.tabBars.buttons.element(boundBy: 0).tap()
            app.buttons["library.brand"].tap()
            let aboutDone = app.buttons["about.done"]
            XCTAssertTrue(aboutDone.waitForExistence(timeout: 5), code)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("narrow-\(code)-4-about", screen: true)
            aboutDone.tap()
            rotated.tap()
            waitForPlayer()
            let capture = app.buttons["player.quickCapture"]
            if !capture.exists { tapControl(app.buttons["player.playPause"]) { capture.exists } }
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("narrow-\(code)-5-player", screen: true)
            capture.tap()
            let frameDone = app.buttons["player.frame.done"]
            XCTAssertTrue(frameDone.waitForExistence(timeout: 15), code)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("narrow-\(code)-6-frame", screen: true)
            frameDone.tap()
            let options = app.buttons["player.options"]
            XCTAssertTrue(options.waitForExistence(timeout: 5), code)
            options.tap()
            XCTAssertTrue(app.buttons["player.settingsDone"].waitForExistence(timeout: 8), code)
            Thread.sleep(forTimeInterval: 1.5)
            keepScreenshot("narrow-\(code)-7-options", screen: true)
        }
    }

    func testEmptyFolderDeletionCanBeCancelledAndConfirmed() {
        let name = "UITest-Delete-" + UUID().uuidString
        app.buttons["文件夹"].tap()

        // A folder needs a name. The button waits for one; on iOS 17 it cannot, and
        // the library says so.
        let prompt = askForFolder()
        prompt.buttons["创建"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        if #available(iOS 18.0, *) {
            XCTAssertTrue(prompt.exists, "The button must do nothing without a name.")
            prompt.buttons["取消"].firstMatch.tap()
        } else {
            let refusal = app.alerts["操作未完成"]
            XCTAssertTrue(refusal.waitForExistence(timeout: 5))
            refusal.buttons["好"].firstMatch.tap()
        }
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))

        createEmptyFolder(named: name, picture: "39-new-folder")
        let folder = app.buttons["folder.\(name)"]

        app.buttons["folder.options.\(name)"].tap()
        app.buttons["folder.delete.\(name)"].tap()
        answerDeletion("删除文件夹“\(name)”？", with: "取消")
        XCTAssertTrue(folder.exists, "Cancelling deletion must preserve the empty folder.")

        app.buttons["folder.options.\(name)"].tap()
        app.buttons["folder.delete.\(name)"].tap()
        answerDeletion("删除文件夹“\(name)”？", with: "删除文件夹")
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
        answerDeletion("删除文件夹“\(name)”？", with: "删除文件夹")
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
        checkThatTheNameStandsOnce(parent)
        XCTAssertTrue(first.isSelected)
        first.tap()
        XCTAssertEqual(app.buttons["selection.review"].label, "已选 0 项")
        XCTAssertFalse(app.buttons["selection.delete"].isEnabled)
        XCTAssertFalse(app.buttons["selection.move"].isEnabled)

        app.buttons["selection.all"].tap()
        XCTAssertEqual(app.buttons["selection.review"].label, "已选 2 项")
        XCTAssertTrue(app.buttons["selection.move"].isEnabled, "Folders can be moved.")
        app.buttons["selection.delete"].tap()
        answerDeletion("删除 2 个文件夹？", with: "删除", picture: "52-delete-folders")

        // Removing both subfolders empties the parent, which is cleaned up like
        // after any other deletion, so the browser returns to the library root.
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["folder.\(parent)"])
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.alerts["操作未完成"].exists)
    }

    /// Both are gone at once, and with them the selection. The bar's buttons are
    /// off from the answer to the question until then.
    func testAFolderAndAFileAreDeletedTogether() {
        let name = "UITest-Mixed-" + UUID().uuidString
        app.buttons["文件夹"].tap()
        createEmptyFolder(named: name)
        // The first one: on a closed iPhone Duo the bar of a selection covers those
        // further down.
        let files = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'media.'"))
        XCTAssertTrue(files.firstMatch.waitForExistence(timeout: 10))
        let folder = app.buttons["folder.\(name)"], file = app.buttons[files.firstMatch.identifier]
        let tabsWereBelow = tabsAreBelow
        app.buttons["library.select"].tap()
        folder.tap()
        file.tap()
        XCTAssertEqual(app.buttons["selection.review"].label, "已选 2 项")
        app.buttons["selection.delete"].tap()
        answerDeletion("删除 1 个文件夹和 1 个文件？", with: "删除", picture: "53-delete-both")
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: folder)
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: file)
        waitForExpectations(timeout: 10)
        XCTAssertTrue(app.buttons["library.import"].waitForExistence(timeout: 5), "The selection goes on.")
        XCTAssertFalse(app.buttons["selection.review"].exists)
        if tabsWereBelow { waitForTabs(below: true, "after a folder and a file were deleted") }
        XCTAssertTrue(files.firstMatch.exists, "The other files are gone.")
        XCTAssertFalse(app.alerts["操作未完成"].exists)
    }

    /// The tabs make room for the bar of a selection, and are back when it has
    /// ended, in whatever way: a folder's page can be left in the middle of it, or
    /// close because everything in it was deleted. On the page that comes up then
    /// they make room again.
    func testTheTabsComeBackHoweverASelectionEnds() throws {
        let select = app.buttons["library.select"]
        XCTAssertTrue(select.waitForExistence(timeout: 10))
        try XCTSkipUnless(tabsAreBelow, "The tabs are not at the bottom here, so they stay.")
        let name = "UITest-Tabs-" + UUID().uuidString
        app.buttons["文件夹"].tap()
        createEmptyFolder(named: name)
        let folder = app.buttons["folder.\(name)"]
        folder.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
        createEmptyFolder(named: "A", in: name)

        select.tap()
        waitForTabs(below: false, "selecting in a folder")
        keepScreenshot("tabs-0-folder")
        goBack(from: name)
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 5))
        waitForTabs(below: true, "after leaving the folder in the middle of it")
        // One bar goes and the other comes: neither may flash or jump.
        keepScreenshots("tabs-1-go", closely: true) {
            select.tap()
            waitForTabs(below: false, "selecting on the page before it")
        }
        keepScreenshots("tabs-2-come-back", closely: true) {
            select.tap()
            waitForTabs(below: true, "after 完成")
        }

        folder.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
        waitForTabs(below: true, "in the folder that was left in the middle of a selection")
        select.tap()
        app.buttons["selection.all"].tap()
        app.buttons["selection.delete"].tap()
        answerDeletion("删除 1 个文件夹？", with: "删除")
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 10))
        waitForTabs(below: true, "after everything in the folder was deleted")
        tab("传文件").tap()
        XCTAssertTrue(app.buttons["transfer.usbHelp"].waitForExistence(timeout: 5))
    }

    /// While an import brings files, the list is read again and again. For each
    /// of these moments the buttons of a selection were off, and a finger that was
    /// on one of them just then had tapped in vain.
    func testTapsCountWhileTheListIsReadAgain() {
        // The items of an open menu are made again with the list, and in most of
        // these moments the system has no place for them. So they are looked for
        // before, in the menu of the same row.
        let options = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'file.options.'")).firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 15))
        let name = String(options.identifier.dropFirst("file.options.".count)) as NSString
        let height = options.frame.midY
        options.tap()
        let several = placeInMenu("多选"), rename = placeInMenu("重命名")
        app.terminate()
        app.launchArguments = ["-prism-sample-media", "-prism-renew-lists"] + Self.chinese
        app.launch()
        // The first one: on a closed iPhone Duo the bar of a selection covers the last.
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'media.'")).firstMatch
        let select = app.buttons["library.select"]
        let review = app.buttons["selection.review"], all = app.buttons["selection.all"]
        let move = app.buttons["selection.move"], cancel = app.buttons["move.cancel"]
        // Long enough for the list to be read again meanwhile.
        let slowTap = 0.4
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        for round in 1...3 {
            select.press(forDuration: slowTap)
            XCTAssertTrue(all.waitForExistence(timeout: 5), "选择, \(round)")
            row.tap()
            XCTAssertEqual(review.label, "已选 1 项", "\(round)")
            all.press(forDuration: slowTap)
            XCTAssertEqual(all.label, "取消全选", "\(round)")
            move.press(forDuration: slowTap)
            XCTAssertTrue(cancel.waitForExistence(timeout: 5), "移动, \(round)")
            cancel.tap()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 5))
            select.press(forDuration: slowTap)
            XCTAssertTrue(all.waitForNonExistence(timeout: 5), "完成, \(round)")
        }
        // A menu stays open, and what is chosen in it counts.
        XCTAssertEqual(options.frame.midY, height, accuracy: 1)
        options.tap()
        choose("多选", at: several, holding: slowTap)
        XCTAssertTrue(review.waitForExistence(timeout: 5), "多选")
        XCTAssertEqual(review.label, "已选 1 项")
        select.tap()
        XCTAssertTrue(review.waitForNonExistence(timeout: 5))
        // A name that is typed meanwhile is taken as it was typed.
        let (stem, format) = (name.deletingPathExtension, name.pathExtension)
        for (old, new) in [(stem, "sample-typed"), ("sample-typed", stem)] {
            app.buttons["file.options.\(old).\(format)"].tap()
            choose("重命名", at: rename, holding: slowTap)
            answerRename(of: "\(old).\(format)", with: new, picture: "73-\(new)-while-read-again")
            XCTAssertTrue(app.buttons["media.\(new).\(format)"].waitForExistence(timeout: 10), new)
        }
    }

    /// Chooses from an open menu as a finger does. Had the menu closed, this would
    /// play a film below it.
    private func choose(_ name: String, at place: CGRect, holding duration: TimeInterval) {
        XCTAssertTrue(app.buttons[name].firstMatch.waitForExistence(timeout: 5), name)
        Thread.sleep(forTimeInterval: 1)
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: place.midX, dy: place.midY))
            .press(forDuration: duration)
    }

    private func placeInMenu(_ name: String, line: UInt = #line) -> CGRect {
        let item = app.buttons[name].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), name, line: line)
        // The menu may still be opening.
        Thread.sleep(forTimeInterval: 1)
        let place = item.frame
        XCTAssertTrue(!place.isEmpty && app.frame.contains(place), "\(name): \(place)", line: line)
        return place
    }

    /// With Reduce Transparency the tab bar has a ground of its own, and from
    /// iOS 26 on there are reports of an empty strip that stays when SwiftUI hides
    /// the bar. The bar of a selection has to go down to the edge all the same.
    func testNothingIsLeftOfTheTabsWithReducedTransparency() throws {
        continueAfterFailure = true
        let select = app.buttons["library.select"], review = app.buttons["selection.review"]
        XCTAssertTrue(select.waitForExistence(timeout: 10))
        try XCTSkipUnless(tabsAreBelow, "The tabs are not at the bottom here, so they stay.")
        func lowestLine(_ name: String) -> CGFloat {
            select.tap()
            waitForTabs(below: false, name)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot(name)
            let line = review.frame.maxY
            select.tap()
            waitForTabs(below: true, "after \(name)")
            return line
        }
        let usual = lowestLine("opaque-1-usual")
        // A failure must not leave the setting on for the tests that follow.
        addTeardownBlock { self.reduceTransparency(false) }
        reduceTransparency(true)
        app.launch()
        XCTAssertTrue(select.waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1.5)
        keepScreenshot("opaque-2-library")
        XCTAssertEqual(lowestLine("opaque-3-selecting"), usual, accuracy: 2, "A strip stayed below the bar")
    }

    /// A folder's page says which folder it is, and says it once. On an iPad the
    /// tabs stand where the title would be: iPadOS 26 leaves the title out, or
    /// puts it in a row below them, as iPadOS 18 always does.
    private func checkThatTheNameStandsOnce(_ name: String, line: UInt = #line) {
        // A bar item is an element around the text in it, so the name may be
        // found twice, but only in one place.
        let places = app.navigationBars[name].staticTexts
            .matching(NSPredicate(format: "label == %@", name)).allElementsBoundByIndex.map(\.frame)
        // iPadOS 27 puts its own buttons into the corner of the narrow window that
        // an iPhone app gets there, and the bar then has no room for the title.
        if places.isEmpty, Self.onIPad, page.frame.width < 400 { return }
        let first = places.first ?? .zero
        // Nor is it cut down to a few letters.
        XCTAssertGreaterThan(first.width, min(100, 10 * CGFloat(name.count)), line: line)
        XCTAssertTrue(places.allSatisfy { $0.contains(CGPoint(x: first.midX, y: first.midY)) }, "\(places)", line: line)
    }

    /// A search covers subfolders at any depth and says where each one is.
    /// Until 0.3.12 it compared only the folders already on screen.
    func testFolderSearchFindsSubfoldersAndSaysWhereTheyAre() {
        let parent = "UITest-Search-" + UUID().uuidString
        app.buttons["文件夹"].tap()
        createEmptyFolder(named: parent)
        app.buttons["folder.\(parent)"].tap()
        XCTAssertTrue(app.navigationBars[parent].waitForExistence(timeout: 5))
        createEmptyFolder(named: "Harbour", in: parent)
        keepScreenshot("folder-page")
        checkThatTheNameStandsOnce(parent)
        goBack(from: parent)
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 5))

        let search = searchField
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        // Keyboards add a space after a suggested word.
        search.typeText("harbour ")
        let found = app.buttons["folder.\(parent)/Harbour"]
        XCTAssertTrue(found.waitForExistence(timeout: 10))
        XCTAssertTrue(found.label.contains(parent), found.label)
        XCTAssertFalse(app.buttons["folder.\(parent)"].exists)
        keepScreenshot("folder-search")

        found.tap()
        XCTAssertTrue(app.navigationBars["Harbour"].waitForExistence(timeout: 5))
        app.buttons["library.settings"].tap()
        app.buttons["folder.deleteCurrent"].tap()
        answerDeletion("删除文件夹“Harbour”？", with: "删除文件夹")
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["没有找到“harbour”"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.alerts["操作未完成"].exists)
        // On iOS 27 the keyboard came back with the page, over the results.
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        keepScreenshot("folder-search-again")
    }

    func testDeletingLastVideoAutomaticallyRemovesFolderAndReturnsToParent() {
        let name = "UITest-AutoPrune-" + UUID().uuidString
        let filename = "sample-legacy.avi"
        app.buttons["文件夹"].tap()
        createEmptyFolder(named: name)

        app.buttons["所有视频"].tap()
        showRows()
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

        // 所有视频 lists the files of every folder, so the moved file stays in
        // the results under its new path. The search is cleared by hand: a tap
        // past the end of the text puts the cursor after it.
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: sourceOptions)
        waitForExpectations(timeout: 10)
        search.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)).tap()
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: filename.count))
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
        answerDeletion("删除 1 个文件？", with: "删除")

        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: folder)
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.navigationBars[name].exists)
        XCTAssertFalse(app.alerts["操作未完成"].exists)
    }

    /// The message comes up although the prompt or the sheet before it is still
    /// closing, and it comes once: every page of the library and the transfer
    /// page show what goes wrong in the library.
    func testATakenNameIsSaidOnceAndChangesNothing() {
        let folder = "UITest-Taken-" + UUID().uuidString
        let film = "sample-legacy.avi"
        tab("传文件").tap()
        XCTAssertTrue(app.buttons["transfer.usbHelp"].waitForExistence(timeout: 5))
        tab("媒体库").tap()

        // A file's new name.
        showRows()
        let options = app.buttons["file.options.sample-portrait.mov"]
        revealByScrolling(options)
        options.tap()
        app.buttons["重命名"].firstMatch.tap()
        answerRename(of: "sample-portrait.mov", with: "sample-rotated", picture: "40-rename")
        dismissFailure("目标位置已存在“sample-rotated.mov”，请使用其他名称。", picture: "41-name-taken")
        XCTAssertTrue(options.exists)

        // A file moved beside one of the same name. The next launch puts a new
        // copy of the sample where the moved one was.
        app.buttons["文件夹"].tap()
        createEmptyFolder(named: folder)
        app.buttons["所有视频"].tap()
        move(film, to: folder)
        XCTAssertTrue(app.buttons["file.options.\(folder)/\(film)"].waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        move(film, to: folder)
        dismissFailure("目标位置已存在“\(film)”，请使用其他名称。", picture: "42-move-refused")
        XCTAssertTrue(app.buttons["file.options.\(film)"].exists)

        // A folder in a folder: the page below has the same message to show.
        app.buttons["文件夹"].tap()
        app.buttons["folder.\(folder)"].tap()
        XCTAssertTrue(app.navigationBars[folder].waitForExistence(timeout: 5))
        createEmptyFolder(named: "Harbour", in: folder)
        createEmptyFolder(named: "Harbour", in: folder)
        dismissFailure("目标位置已存在“Harbour”，请使用其他名称。", picture: "43-folder-taken")

        tab("传文件").tap()
        XCTAssertTrue(app.buttons["transfer.usbHelp"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(app.alerts.count, 0, "The library's message must not follow to this page.")
        tab("媒体库").tap()
        app.buttons["library.settings"].tap()
        app.buttons["folder.deleteCurrent"].tap()
        answerDeletion("删除文件夹“\(folder)”？", with: "删除文件夹", picture: "44-delete-folder")
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 10))
    }

    /// In the prompt that asks for a file's or a folder's new name.
    private func answerRename(of name: String, with newName: String, picture: String? = nil) {
        let prompt = app.alerts["重命名"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        let field = prompt.textFields.firstMatch
        XCTAssertEqual(field.value as? String, name)
        // Beyond the end of the text, which puts the cursor behind it.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: name.count))
        field.typeText(newName)
        XCTAssertEqual(field.value as? String, newName)
        if let picture { keepScreenshot(picture) }
        prompt.buttons["保存"].firstMatch.tap()
    }

    /// Folders come from a computer with what is in them. Here they get other
    /// names, one of them while it is open, and go into each other, all of it
    /// with their files.
    func testFoldersAreRenamedAndMovedWithWhatIsInThem() throws {
        let (address, session) = try receiverOfAnEmptyLibrary()
        let picture = app.screenshot().pngRepresentation
        for (name, folder) in [("封面.png", "旅行 2026"), ("日出.png", "旅行 2026/第 1 天"),
                               ("海边.png", "旅行 2026/第 1 天"), ("单张.png", nil)] {
            let saved = try answer(from: address, upload(name, folder: folder, address, session), body: picture)
            XCTAssertTrue(saved.hasPrefix("HTTP/1.1 201"), saved)
            XCTAssertEqual(try nameOfSavedFile(in: saved), folder.map { $0 + "/" + name } ?? name)
        }
        // The reason arrives although the file is still being sent.
        let outside = try answer(from: address, upload("外面.png", folder: "旅行 2026/../..", address, session), body: Data(count: 8_000_000))
        XCTAssertTrue(outside.hasPrefix("HTTP/1.1 400"), outside)
        XCTAssertTrue(app.staticTexts["单张.png"].firstMatch.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("60-folders-received")
        tab("媒体库").tap()
        app.buttons["文件夹"].tap()

        // From its menu in the list.
        chooseAction("rename", ofFolder: "旅行 2026")
        answerRename(of: "旅行 2026", with: "春天", picture: "61-rename-folder")
        XCTAssertTrue(app.buttons["folder.春天"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["folder.旅行 2026"].exists)

        // From its own page, which stays and shows the new name.
        app.buttons["folder.春天"].tap()
        XCTAssertTrue(app.navigationBars["春天"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["file.options.春天/封面.png"].waitForExistence(timeout: 10))
        app.buttons["folder.春天/第 1 天"].tap()
        XCTAssertTrue(app.navigationBars["第 1 天"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["file.options.春天/第 1 天/日出.png"].waitForExistence(timeout: 10))
        app.buttons["library.settings"].tap()
        app.buttons["folder.renameCurrent"].tap()
        answerRename(of: "第 1 天", with: "清晨")
        XCTAssertTrue(app.navigationBars["清晨"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["file.options.春天/清晨/日出.png"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["file.options.春天/清晨/海边.png"].exists)
        checkThatTheNameStandsOnce("清晨")
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("62-open-folder-renamed")
        goBack(from: "清晨")
        XCTAssertTrue(app.navigationBars["春天"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["folder.春天/清晨"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["folder.春天/第 1 天"].exists)

        // Out of its folder. Neither the place where it is nor itself is offered.
        chooseAction("move", ofFolder: "春天/清晨")
        let library = app.buttons["move.destination.library"]
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("63-move-folder")
        XCTAssertFalse(app.buttons["move.destination.春天"].exists)
        XCTAssertFalse(app.buttons["move.destination.春天/清晨"].exists)
        library.tap()
        XCTAssertTrue(app.buttons["folder.春天/清晨"].waitForNonExistence(timeout: 10))
        goBack(from: "春天")
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["folder.清晨"].waitForExistence(timeout: 10))

        // A name that is taken changes nothing.
        chooseAction("rename", ofFolder: "清晨")
        answerRename(of: "清晨", with: "春天")
        dismissFailure("目标位置已存在“春天”，请使用其他名称。", picture: "64-folder-name-taken")
        XCTAssertTrue(app.buttons["folder.清晨"].exists)

        // A folder and a file together, into one that is made on the way.
        app.buttons["library.select"].tap()
        app.buttons["folder.清晨"].tap()
        app.buttons["media.单张.png"].tap()
        XCTAssertEqual(app.buttons["selection.review"].label, "已选 2 项")
        app.buttons["selection.move"].tap()
        nameNewFolder("合集", after: "春天", picture: "65-move-to-new-folder")
        XCTAssertTrue(app.navigationBars["移动到文件夹"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["folder.合集"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["library.import"].waitForExistence(timeout: 5), "The selection goes on.")
        XCTAssertFalse(app.buttons["folder.清晨"].exists)
        XCTAssertFalse(app.buttons["media.单张.png"].exists)

        // On the page of a folder the new one is made in it.
        app.buttons["folder.合集"].tap()
        XCTAssertTrue(app.navigationBars["合集"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["file.options.合集/单张.png"].waitForExistence(timeout: 10))
        chooseAction("move", ofFolder: "合集/清晨")
        nameNewFolder("早上", in: "合集", byReturn: true, picture: "66-move-to-new-folder-inside")
        XCTAssertTrue(app.buttons["folder.合集/早上"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["folder.合集/清晨"].exists)

        // With the last thing in it the open folder goes, and its page closes.
        app.buttons["library.select"].tap()
        app.buttons["selection.all"].tap()
        XCTAssertEqual(app.buttons["selection.review"].label, "已选 2 项")
        app.buttons["selection.move"].tap()
        let spring = app.buttons["move.destination.春天"]
        XCTAssertTrue(spring.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["move.destination.合集"].exists)
        XCTAssertFalse(app.buttons["move.destination.合集/早上"].exists)
        XCTAssertFalse(app.buttons["move.destination.合集/早上/清晨"].exists)
        spring.tap()
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["folder.合集"].waitForNonExistence(timeout: 10))
        app.buttons["folder.春天"].tap()
        XCTAssertTrue(app.buttons["file.options.春天/单张.png"].waitForExistence(timeout: 10))
        app.buttons["folder.春天/早上"].tap()
        XCTAssertTrue(app.navigationBars["早上"].waitForExistence(timeout: 5))
        app.buttons["folder.春天/早上/清晨"].tap()
        XCTAssertTrue(app.navigationBars["清晨"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["file.options.春天/早上/清晨/日出.png"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["file.options.春天/早上/清晨/海边.png"].exists)
        XCTAssertEqual(app.alerts.count, 0)
    }

    /// Up to 0.3.16 folders stayed in the order of their names under every other
    /// one. On a page with nothing but folders the menu seemed to do nothing.
    func testFoldersFollowTheChosenOrder() throws {
        let (address, session) = try receiverOfAnEmptyLibrary()
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).pngData { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        func send(_ name: String, to folder: String, _ size: Int) throws {
            let saved = try answer(from: address, upload(name, folder: folder, address, session), body: picture + Data(count: size))
            XCTAssertTrue(saved.hasPrefix("HTTP/1.1 201"), saved)
        }
        // By name, time and size, up and down, they come in six different orders.
        try send("a.png", to: "Beach/Zoo", 100_000)
        try send("b.png", to: "Beach/Dunes", 200_000)
        try send("c.png", to: "Alps", 900_000)
        try send("d.png", to: "City", 600_000)
        tab("媒体库").tap()
        app.buttons["文件夹"].tap()
        XCTAssertTrue(app.buttons["folder.City"].waitForExistence(timeout: 15))
        sort(by: "导入时间", "升序")
        checkRows(["Beach", "Alps", "City"], picture: "74-folders-oldest-first")
        sort(by: "导入时间", "降序")
        checkRows(["City", "Alps", "Beach"], picture: "75-folders-newest-first")
        sort(by: "文件大小", "降序")
        checkRows(["Alps", "City", "Beach"])
        sort(by: "文件大小", "升序")
        checkRows(["Beach", "City", "Alps"])
        sort(by: "名称", "升序")
        checkRows(["Alps", "Beach", "City"])
        sort(by: "名称", "降序")
        checkRows(["City", "Beach", "Alps"])

        // Under the time a new name leaves a folder where it is, and what comes
        // into one brings it to the top.
        sort(by: "导入时间", "降序")
        chooseAction("rename", ofFolder: "Alps")
        answerRename(of: "Alps", with: "Zermatt")
        checkRows(["City", "Zermatt", "Beach"])
        try send("e.png", to: "Beach", 1_000)
        checkRows(["Beach", "City", "Zermatt"], picture: "76-folders-after-an-import")

        // What is in a folder too, with its folders above its files.
        try send("f.png", to: "Beach", 1)
        app.buttons["folder.Beach"].tap()
        XCTAssertTrue(app.navigationBars["Beach"].waitForExistence(timeout: 5))
        checkRows(["Beach/Dunes", "Beach/Zoo", "f.png", "e.png"])
        sort(by: "导入时间", "升序")
        checkRows(["Beach/Zoo", "Beach/Dunes", "e.png", "f.png"], picture: "77-folders-in-a-folder")
        sort(by: "文件大小", "升序")
        checkRows(["Beach/Zoo", "Beach/Dunes", "f.png", "e.png"])

        // And what a search finds in all of them.
        goBack(from: "Beach")
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 5))
        sort(by: "导入时间", "升序")
        searchField.tap()
        searchField.typeText("z")
        checkRows(["Beach/Zoo", "Zermatt"], picture: "78-folders-found")
        XCTAssertEqual(app.alerts.count, 0)
    }

    private func sort(by choice: String, _ direction: String, line: UInt = #line) {
        let menu = app.buttons["library.sort"]
        for title in [choice, direction] where !menu.label.contains(title) {
            menu.tap()
            let item = app.buttons[title].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), title, line: line)
            item.tap()
            XCTAssertTrue(item.waitForNonExistence(timeout: 5), title, line: line)
        }
        XCTAssertEqual(menu.label, "排序方式，\(choice)，\(direction)", line: line)
    }

    /// The page shows these folders and files and no others, in this order from
    /// the top. Folders by their paths, files by their names.
    private func checkRows(_ rows: [String], picture: String? = nil, line: UInt = #line) {
        let end = Date(timeIntervalSinceNow: 10)
        while shownRows() != rows, Date() < end { Thread.sleep(forTimeInterval: 0.3) }
        if let picture {
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot(picture)
        }
        XCTAssertEqual(shownRows(), rows, line: line)
    }

    private func shownRows() -> [String] {
        var heights = [String: CGFloat]()
        func look(in element: XCUIElementSnapshot) {
            let name = element.identifier
            if element.elementType == .button, !name.hasPrefix("folder.options."),
               let kind = ["folder.", "media."].first(where: name.hasPrefix) {
                heights[String(name.dropFirst(kind.count))] = element.frame.midY
            }
            element.children.forEach(look)
        }
        if let page = try? app.snapshot() { look(in: page) }
        return heights.sorted { $0.value < $1.value }.map(\.key)
    }

    /// `action` as in the identifiers of a folder's menu.
    private func chooseAction(_ action: String, ofFolder path: String) {
        let options = app.buttons["folder.options.\(path)"]
        XCTAssertTrue(options.waitForExistence(timeout: 10), path)
        options.tap()
        let choice = app.buttons["folder.\(action).\(path)"]
        XCTAssertTrue(choice.waitForExistence(timeout: 5), "\(action) \(path)")
        choice.tap()
    }

    /// In the sheet that asks where to move something. `taken`: a name that is
    /// tried first and is there already. `byReturn`: with the keyboard's own key.
    private func nameNewFolder(_ name: String, after taken: String? = nil, in parent: String? = nil,
                               byReturn: Bool = false, picture: String) {
        let open = app.buttons["move.newFolder"], create = app.buttons["move.create"]
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        open.tap()
        let field = app.textFields["move.nameInput"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["新建文件夹"].exists)
        XCTAssertFalse(create.isEnabled, "A folder needs a name.")
        if let parent { XCTAssertTrue(app.staticTexts["将在“\(parent)”中创建。"].exists, app.debugDescription) }
        // The keyboard comes with the page, without a tap on the field.
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: field)
        waitForExpectations(timeout: 8)
        if let taken {
            // It is said on the page, which stays open for another name.
            let refusal = app.staticTexts["目标位置已存在“\(taken)”，请使用其他名称。"]
            for byReturn in [false, true] {
                field.typeText(taken)
                if byReturn { field.typeText("\n") } else { create.tap() }
                XCTAssertTrue(refusal.waitForExistence(timeout: 5))
                Thread.sleep(forTimeInterval: 1)
                keepScreenshot(byReturn ? "72-new-folder-taken-by-return" : "71-new-folder-taken")
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: taken.count))
                XCTAssertFalse(refusal.exists)
                XCTAssertFalse(create.isEnabled)
            }
        }
        field.typeText(name)
        XCTAssertTrue(create.isEnabled)
        keepScreenshot(picture)
        if byReturn { field.typeText("\n") } else { create.tap() }
        XCTAssertTrue(field.waitForNonExistence(timeout: 10))
    }

    private func move(_ path: String, to folder: String) {
        let options = app.buttons["file.options.\(path)"]
        XCTAssertTrue(options.waitForExistence(timeout: 20), path)
        scrollClear(options)
        options.tap()
        app.buttons["file.move.\(path)"].tap()
        let destination = app.buttons["move.destination.\(folder)"]
        XCTAssertTrue(destination.waitForExistence(timeout: 10))
        destination.tap()
    }

    /// An import takes minutes from a drive, and can fail while something else is
    /// open. That stays open, and what the library has to say comes afterwards.
    func testAMessageOfTheLibraryWaitsForWhatIsOpen() throws {
        continueAfterFailure = true
        let note = FileManager.default.temporaryDirectory.appendingPathComponent("fail-on.txt")
        try? FileManager.default.removeItem(at: note)
        app.terminate()
        app.launchArguments = ["-prism-sample-media", "-prism-fail-on", note.path] + Self.chinese
        app.launch()
        XCTAssertTrue(app.buttons["library.brand"].waitForExistence(timeout: 15))
        // Each page had an alert for the message once, and on iOS 17 the page out
        // of sight took it away again.
        tab("传文件").tap()
        XCTAssertTrue(app.buttons["transfer.usbHelp"].waitForExistence(timeout: 5))
        tab("媒体库").tap()

        let message = app.alerts["操作未完成"]
        func check(_ place: String, _ identifier: String) throws {
            let button = app.buttons[identifier]
            func close() {
                // The player's own buttons hide while a film plays.
                if place == "film" { tapControl(button) { !button.exists } } else { button.tap() }
                XCTAssertTrue(button.waitForNonExistence(timeout: 8), place)
            }
            XCTAssertTrue(button.waitForExistence(timeout: 20), place)
            // The library fails as the app takes the note away.
            try Data().write(to: note)
            expectation(for: NSPredicate { _, _ in !FileManager.default.fileExists(atPath: note.path) }, evaluatedWith: nil)
            waitForExpectations(timeout: 10)
            // SwiftUI closed what was open for the alert, and after a film the
            // alert went by itself.
            XCTAssertFalse(message.waitForExistence(timeout: 4), place)
            XCTAssertTrue(button.exists, "\(place) was closed")
            close()
            XCTAssertTrue(message.waitForExistence(timeout: 8), "\(place): \(app.debugDescription)")
            Thread.sleep(forTimeInterval: 2)
            keepScreenshot("55-message-\(place)")
            XCTAssertTrue(message.exists, "\(place): The message went away by itself.")
            if message.exists { message.buttons["好"].firstMatch.tap() }
            XCTAssertTrue(message.waitForNonExistence(timeout: 5), place)
            Thread.sleep(forTimeInterval: 1)
            XCTAssertFalse(message.exists, "\(place): The message came back.")
        }
        app.buttons["library.brand"].tap()
        try check("about", "about.done")
        // From the results of a search, which is a page of its own to the system.
        app.buttons["所有图片"].tap()
        searchField.tap()
        searchField.typeText("sample\n")
        app.buttons["media.sample-still.png"].tap()
        try check("picture", "photo.close")
        // Last, as the player does not run on an Intel Mac.
        app.buttons["所有视频"].tap()
        app.buttons["media.sample-motion.mp4"].tap()
        try check("film", "player.close")
    }

    private func dismissFailure(_ message: String, picture: String) {
        let failure = app.alerts["操作未完成"]
        XCTAssertTrue(failure.waitForExistence(timeout: 10), "\(picture): \(app.debugDescription)")
        XCTAssertTrue(failure.staticTexts[message].exists, "\(picture): \(failure.debugDescription)")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(app.alerts["无法完成传输"].exists, picture)
        keepScreenshot(picture)
        failure.buttons["好"].firstMatch.tap()
        expectation(for: NSPredicate(format: "count == 0"), evaluatedWith: app.alerts)
        waitForExpectations(timeout: 10)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(app.alerts.count, 0, "\(picture): the message must not come back.")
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
        tab("传文件").tap()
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

        tab("传文件").tap()
        XCTAssertTrue(app.buttons["transfer.fileImport"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "transfer.fileImport").count, 1)
        XCTAssertEqual(app.buttons.matching(identifier: "transfer.usbHelp").count, 1)
        XCTAssertEqual(app.navigationBars.buttons.matching(identifier: "从文件导入").count, 0)
    }

    /// The receiver itself: turned on in the app, then asked what the upload
    /// page in a computer's browser asks it.
    func testWiFiTransferSaysWhatFitsAndTakesAFile() throws {
        tab("传文件").tap()
        XCTAssertTrue(app.staticTexts["开启后，网页上也会显示可用空间。"].waitForExistence(timeout: 5))
        let (address, session) = try startReceiver()
        keepScreenshot("17-transfer-on")
        let copy = app.buttons["transfer.copy"]
        touchBeside(copy)
        XCTAssertTrue(waitForLabel(copy, "地址已复制", timeout: 5))
        let page = try answer(from: address, ["GET \(session) HTTP/1.1"])
        XCTAssertTrue(page.hasPrefix("HTTP/1.1 200"), page)
        XCTAssertTrue(page.contains("把视频、图片或文件夹拖到这里"))

        // The page asks about each file before it sends it.
        let small = try answer(from: address, ["GET \(session)status HTTP/1.1", "X-Prism-File-Size: 1000"])
        XCTAssertTrue(small.contains("\"fits\":true"), small)
        let huge = try answer(from: address, ["GET \(session)status HTTP/1.1", "X-Prism-File-Size: 1000000000000000"])
        XCTAssertTrue(huge.contains("\"fits\":false"), huge)
        for (name, isRefused) in [("好.mp4", false), ("坏\\.mp4", true)] {
            let target = session + "upload?name=" + (name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
            let asked = try answer(from: address, ["GET \(session)status HTTP/1.1", "X-Prism-Upload-Target: \(target)"])
            XCTAssertTrue(asked.hasPrefix("HTTP/1.1 200"), asked)
            XCTAssertEqual(asked.contains("\"refusal\":"), isRefused, asked)
        }

        // A red dot. The page sends a file again when the answer got lost.
        let image = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="))
        let id = UUID().uuidString
        let name = "电脑传来的 👨‍👩‍👧 " + id.prefix(8)
        for _ in 1...2 {
            let saved = try answer(from: address, upload("\(name).png", address, session) + ["X-Prism-Upload-ID: \(id)"],
                                   body: image)
            XCTAssertTrue(saved.hasPrefix("HTTP/1.1 201"), saved)
            XCTAssertTrue(saved.contains("\(name).png"), saved)
        }
        // One that cannot fit is refused at once, before its content arrives.
        let refused = try answer(from: address, upload("huge.mp4", address, session) + ["Content-Length: 1000000000000000"])
        XCTAssertTrue(refused.hasPrefix("HTTP/1.1 507"), refused)

        // Half a file: a row that is being received, then one that failed.
        let long = "2026 年春天和家人一起旅行时拍的录像，第三天清晨在海边等日出，下午收拾行李的片段 第二部分.mp4"
        try sendHalf(of: 4_000_000, to: address, upload(long, address, session)) {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+%")).firstMatch
                .waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 3)
            // Nothing more comes, so there is no speed.
            XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '/s'")).firstMatch.exists)
            keepScreenshot("18-transfer-receiving")
        }
        XCTAssertTrue(app.staticTexts["上传中断，请保持同一 Wi-Fi 并重试。"].waitForExistence(timeout: 10))
        keepScreenshot("19-transfer-interrupted")
        // The dot before the line that says so was as blue as in good times.
        let status = app.staticTexts["transfer.status"].firstMatch.frame
        let dot = lightestColour(in: CGRect(x: status.minX - 16, y: status.minY, width: 14, height: min(status.height, 20)))
        XCTAssertGreaterThan(dot.red, dot.blue + 0.2, "The dot is not red: \(dot)")

        tab("媒体库").tap()
        app.buttons["所有图片"].tap()
        XCTAssertTrue(app.buttons["media.\(name).png"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["media.\(name) (2).png"].exists)
        tab("传文件").tap()
        app.switches["transfer.toggle"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["transfer.address"].firstMatch.waitForNonExistence(timeout: 5))
    }

    /// 20 seconds of one colour, compressed. The samples are too short to go on
    /// where they were left.
    private static let longClip = """
        7VRfaBxFGJ+7XGxaQnuNEWqtODFViE3udu/OcIluyRGCV0w0D1poEc653dncevsvs3OXu6DmIhVSKAiNqMQitcUKIlQs1QctKdIH7ZPogymIIJ
        RaX1qfJA+a85u9u+RaY0UsIjTLfjPffPP7/sz3fTMIIazzsmt4joVQEIkZKEaKqmy5CRmhkGk5ThEhZFrFnIZu+FquIvQURgEk/rUvcCPq5vUQ
        uuUXBLufcUbywD/H877Plj9bA7/o1n7W9Xsc6KC/3E017sG8i5oeX9Oo2/V1W+KWZhBgsKXdfHaw1orQsxf8RV9OM1ljp2hotBm5H9ZOmtiaSQ
        Um+INl2DownUXLN9oc5m6ttrdLY1RvOkZ7gZm4xgff8XjWBP4Lj3taE+ZjUbS/SIU4+EGUhjndQLSPAh6bRrYU60+sV4gd1SqMSUANBzTUXv0R
        7ZyA+cPRBzudrypzoiptYhgqvTt+JIA25a4Otxz98qPfl5eFdtglnluPRFBnlrN6mlu+qRHa4XG/BI2Ix0FN8Ek4WUO+pb63GWg70L1AXUA9QO
        K0A0ApoH0ia6CnNtmr2/Qb9BnYm246HciDJ2HeCtQBdHedOut0D1Dib/bjd6j+Ks7jqrOW79AxmJWCxsWVedSi/iy+rubrAVeKEdc1m1utzajd
        wTadUbg7m9+0NALroHNXa7Wa/37k53NXLqU/faN3CV/qvnZdNCzuw6rDKJaBZXFZSuK4TOUBfQA20hEARMfGR57oS+DU/mFAalSFjWHHLZtU5z
        gmSfG+mBSLgzDHuTsYjU5NTUXEzXVMYkccNhEVXiI5bpmAcVxuOLY3iFWSJaoiY7idityPNZo1HTWvyIPSoISJTcyyRxWpFB+USnI8ji2qFKwc
        9gpZ4GQJu14ZlGHMME2RIxJowYAto0S1jG8TVDKM2BNUiSWwmmOORTJCF3NGTdPwlBhOlpKaykGkTlqKBDEQbdqxQUHulWWsE49nXC9vuAJRMz
        DpZhxd9yhX+mKY5xhoeEocm46TJzlYZBoyGXumodI1gYRt5vtQDYtwEYdhc8pMAiCQZ80CI+WM6lgu4bBWIUnwdBs2mAAgIwKjM2JRYWqKGhM5
        7sIR8rQM20qyzmTgRRS+VWpTtcCVhIR9bZESRr0c6DI1sxou6DFVUZmOLXhUqIgKFqAVkfCkiEWRIv3AusKsP5OS0j8AjMepqySw4UKOoaJQAn
        BFJqF+ohioAi3YS+deCWZWHjtz/sTKhe/OXBw/e+iFE9eLezZVxx458OvsB2fv+6Ta/XrrMXTk1WviLdqSWrh/7iF4Kd8W2ltTC3t+Sc33HOoQ
        klmQbEstDDweLsfeCj/ZAIFo34vhl0dPBUKLdVQ4tXDg8/DMfE+lBqvLjN/CM5cvPr+G255aKL0WemBl9BQKrbqQ6NwsOl1dOb53b2vXztTiwx
        2nAyuXl3/qPvz+9Px7V779+nxU6taXjo5UDqO2pbGXhm5L2JV/G3ZUZHrxfxp15XYlO/Wf9si6YVf+ebJTG5290dkbnX2ndPa2prBnUPDpGmw1
        6nAVhc79AQ==
        """

    /// Opened again, a longer video goes on where it was left. It says so for
    /// five seconds, beside the way back to its start.
    func testALongerVideoGoesOnWhereItWasLeft() throws {
        let (address, session) = try receiverOfAnEmptyLibrary()
        let name = "二十秒.mp4"
        let saved = try answer(from: address, upload(name, address, session), body: longVideo())
        XCTAssertTrue(saved.hasPrefix("HTTP/1.1 201"), saved)
        tab("媒体库").tap()
        let row = app.buttons["media.\(name)"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        let clock = app.staticTexts["player.currentTime"], restart = app.buttons["player.restart"]
        // A slow Simulator can miss the five seconds.
        for round in 1...3 {
            row.tap()
            waitForPlayer()
            stepToPause()
            let timeline = app.descendants(matching: .any)["player.timeline"]
            timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
                .press(forDuration: 0.1, thenDragTo: timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)))
            expectation(for: NSPredicate { _, _ in self.seconds(clock.label) > 9 }, evaluatedWith: nil)
            waitForExpectations(timeout: 10)
            tapControl(app.buttons["player.close"]) { !clock.exists }
            expectation(for: NSPredicate(format: "label CONTAINS %@", "上次看到 1"), evaluatedWith: row)
            waitForExpectations(timeout: 10)
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("22b-watched")
            checkWatchedLine(of: row)

            row.tap()
            guard restart.waitForExistence(timeout: 20) else { return XCTFail("It started from the beginning") }
            let place = (try? restart.snapshot())?.frame
            if round == 1 { keepScreenshot("22-resumed") }
            if let place { touchBeside(place) }
            let fromTheStart = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                clock.exists && self.seconds(clock.label) < 8 && !restart.exists
            }, object: nil)
            if XCTWaiter().wait(for: [fromTheStart], timeout: 6) == .completed { return }
            tapControl(app.buttons["player.close"]) { !clock.exists }
        }
        XCTFail("The way back to the start had no effect")
    }

    /// The page began at the first video, however far down the current one was.
    func testTheCurrentListOpensAtTheCurrentVideo() throws {
        let (address, session) = try receiverOfAnEmptyLibrary()
        let video = try longVideo()
        for number in 1...14 {
            let saved = try answer(from: address, upload(String(format: "片段 %02d.mp4", number), address, session), body: video)
            XCTAssertTrue(saved.hasPrefix("HTTP/1.1 201"), saved)
        }
        tab("媒体库").tap()
        // The newest stand first.
        let oldest = app.buttons["media.片段 01.mp4"]
        scrollClear(oldest)
        oldest.tap()
        waitForPlayer()
        stepToPause()
        let queue = app.buttons["player.queue"]
        tapControl(app.buttons["player.options"]) { queue.exists }
        queue.tap()
        XCTAssertTrue(app.navigationBars["当前列表"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("23-long-list")
        checkCurrentVideoIsInSight("片段 01.mp4")
    }

    /// In the player's current list, which is open.
    private func checkCurrentVideoIsInSight(_ name: String) {
        // Not a button, like the others of the list.
        let current = app.descendants(matching: .any)["player.queue." + name].firstMatch
        XCTAssertTrue(current.exists && page.frame.contains(current.frame), "The current video is out of sight")
        XCTAssertEqual(current.value as? String, "当前视频")
    }

    /// The line that gives the reason never showed: something else switched the
    /// receiver off a second time, and then it only said that it was off. It
    /// said so to people who had never switched it on, too.
    func testLeavingTheAppSaysWhyReceivingStopped() throws {
        func leaveAndComeBack() {
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 3)
            app.activate()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
            XCTAssertTrue(app.switches["transfer.toggle"].firstMatch.waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 2)
        }
        tab("传文件").tap()
        let status = app.staticTexts["transfer.status"]
        leaveAndComeBack()
        XCTAssertFalse(status.exists, "Off, and never on")
        _ = try startReceiver()
        XCTAssertTrue(status.exists)
        leaveAndComeBack()
        XCTAssertEqual(status.label, "锁屏或离开 Prism 后会停止接收，请重新开启传输。")
        XCTAssertEqual(app.switches["transfer.toggle"].firstMatch.value as? String, "0")
        keepScreenshot("36-receiving-stopped")
    }

    /// Such a page closed by itself when the row that had opened it left the
    /// list underneath: the audit's larger text did that to a licence.
    func testPagesInsideSheetsStayOpenWhenTheDeviceTurns() {
        func turnAndBack(_ page: String) {
            for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
                XCUIDevice.shared.orientation = orientation
                Thread.sleep(forTimeInterval: 2)
                XCTAssertTrue(app.navigationBars[page].exists, "\(page) closed when the device was turned")
            }
        }
        app.buttons["library.brand"].tap()
        let license = app.buttons["about.license.D-DIN-OFL"], font = "D-DIN 字体（SIL OFL 1.1）"
        // On iOS 18 it begins under the bar at the screen's lower edge.
        scrollClear(license)
        license.tap()
        XCTAssertTrue(app.navigationBars[font].waitForExistence(timeout: 5))
        turnAndBack(font)
        goBack(from: font)
        XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5))
        app.buttons["about.done"].tap()

        let motion = app.buttons["media.sample-motion.mp4"]
        XCTAssertTrue(motion.waitForExistence(timeout: 10))
        motion.tap()
        waitForPlayer()
        stepToPause()
        let queue = app.buttons["player.queue"]
        tapControl(app.buttons["player.options"]) { queue.exists }
        queue.tap()
        XCTAssertTrue(app.navigationBars["当前列表"].waitForExistence(timeout: 5))
        turnAndBack("当前列表")
    }

    /// The licences ask to come with the app in full. Each page is read from its
    /// first paragraph to its last one. In the largest text a paragraph is higher
    /// than the screen; the pictures show whether it is drawn.
    func testEveryLicenceCanBeReadToItsEnd() {
        continueAfterFailure = true
        typealias Page = (resource: String, title: String, first: String, last: String)
        let pages: [Page] = [
            ("THIRD-PARTY-NOTICES", "第三方组件说明", "Prism 使用下列开源组件", "D-DIN Regular and Bold"),
            ("MPVKit-LICENSE", "MPVKit · libmpv · FFmpeg (LGPL)", "GNU LESSER GENERAL PUBLIC LICENSE", "choose that version for the"),
            ("LGPL-2.1", "GNU LGPL v2.1", "GNU LESSER GENERAL PUBLIC LICENSE", "That's all there is to it!"),
            ("GPL-3.0", "GNU GPL v3", "GNU GENERAL PUBLIC LICENSE", "why-not-lgpl.html"),
            ("Apache-2.0", "Apache License 2.0", "MoltenVK 1.4.2", "limitations under the License."),
            ("OTHER-LICENSES", "MIT · BSD · ISC · zlib · FreeType", "Their copyright notices and licences", "authorization of the copyright holder."),
            ("D-DIN-OFL", "D-DIN 字体（SIL OFL 1.1）", "Datto", "OTHER DEALINGS IN THE FONT SOFTWARE."),
        ]
        func paragraph(_ words: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        }
        func openPage(_ page: Page, size: String) {
            let row = app.buttons["about.license." + page.resource]
            scrollClear(row)
            row.tap()
            XCTAssertTrue(app.navigationBars[page.title].waitForExistence(timeout: 5), page.title)
            XCTAssertTrue(paragraph(page.first).waitForExistence(timeout: 5), "\(page.title) does not begin with its first paragraph")
            keepScreenshot("license-\(page.resource)-\(size)-1")
        }
        func read(_ page: Page) {
            openPage(page, size: "l")
            let last = paragraph(page.last)
            var flicks = 0
            while !(last.exists && last.isHittable), flicks < 100 {
                app.swipeUp(velocity: .fast)
                flicks += 1
                if flicks == 3 { keepScreenshot("license-\(page.resource)-l-2") }
            }
            XCTAssertTrue(last.exists && last.isHittable, "\(page.title) was not read to its end in \(flicks) flicks")
            print("LICENSE \(page.resource): \(flicks) flicks")
            keepScreenshot("license-\(page.resource)-l-3")
            goBack(from: page.title)
            XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5))
        }
        app.buttons["library.brand"].tap()
        XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5))
        pages.forEach(read)

        app.terminate()
        app.launchArguments = ["-prism-sample-media", "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXXXL"] + Self.chinese
        app.launch()
        XCTAssertTrue(app.buttons["library.brand"].waitForExistence(timeout: 15))
        app.buttons["library.brand"].tap()
        XCTAssertTrue(app.buttons["about.done"].waitForExistence(timeout: 5))
        openPage(pages[3], size: "ax5")
        for number in 2...4 {
            app.swipeUp(velocity: .fast)
            keepScreenshot("license-\(pages[3].resource)-ax5-\(number)")
        }
    }

    /// The text size can be changed in Control Center while a page is open. On
    /// iOS 26 a licence closed by itself then.
    func testPagesOfTheAboutSheetStayOpenWhenTheTextSizeChanges() {
        continueAfterFailure = true
        let brand = app.buttons["library.brand"], done = app.buttons["about.done"]
        let pages = [("about.language", "语言"), ("about.license.THIRD-PARTY-NOTICES", "第三方组件说明")]
        // The second time the sheet's own page has been through other sizes too.
        for changesBefore in [false, true] {
            XCTAssertTrue(brand.waitForExistence(timeout: 15))
            brand.tap()
            XCTAssertTrue(done.waitForExistence(timeout: 5))
            if changesBefore { showOtherTextSizes() }
            for (link, title) in pages {
                let entry = app.buttons[link], bar = app.navigationBars[title]
                revealByScrolling(entry)
                entry.tap()
                XCTAssertTrue(bar.waitForExistence(timeout: 5), title)
                showOtherTextSizes()
                XCTAssertTrue(bar.exists, "\(title) closed by itself, \(changesBefore ? "second" : "first") time")
                if bar.exists { goBack(from: title) }
                XCTAssertTrue(done.waitForExistence(timeout: 5))
            }
            done.tap()
        }
    }

    /// And the viewer went back to the picture it had opened with.
    func testTheViewerKeepsItsPictureWhenTheTextSizeChanges() throws {
        let (address, session) = try receiverOfAnEmptyLibrary()
        let picture = app.screenshot().pngRepresentation
        for name in ["甲.png", "乙.png"] {
            let saved = try answer(from: address, upload(name, address, session), body: picture)
            XCTAssertTrue(saved.hasPrefix("HTTP/1.1 201"), saved)
        }
        tab("媒体库").tap()
        app.buttons["所有图片"].tap()
        // The newest comes first.
        let first = app.buttons["media.乙.png"], close = app.buttons["photo.close"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["1 / 2"].waitForExistence(timeout: 5), app.debugDescription)
        app.swipeLeft()
        XCTAssertTrue(app.staticTexts["2 / 2"].waitForExistence(timeout: 5), app.debugDescription)
        showOtherTextSizes()
        XCTAssertTrue(app.staticTexts["2 / 2"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.navigationBars["甲"].exists)
        // It still turns the pages, and closes.
        app.swipeRight()
        XCTAssertTrue(app.staticTexts["1 / 2"].waitForExistence(timeout: 5), app.debugDescription)
        close.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 10))
    }

    /// The next photo takes the place of a deleted one, and after the last of the
    /// list the one before it. With the only one left the viewer closes, and here
    /// the page of its folder as well, which goes when it is empty.
    func testPhotosAreDeletedWhereTheyAreLookedAt() throws {
        let (address, session) = try receiverOfAnEmptyLibrary()
        for (number, colour) in [UIColor.red, .green, .blue].enumerated() {
            let size = CGSize(width: 300, height: 400)
            let photo = UIGraphicsImageRenderer(size: size).pngData { context in
                colour.setFill()
                context.fill(CGRect(origin: .zero, size: size))
            }
            let saved = try answer(from: address, upload("图 \(number + 1).png", folder: "相册", address, session), body: photo)
            XCTAssertTrue(saved.hasPrefix("HTTP/1.1 201"), saved)
        }
        tab("媒体库").tap()
        app.buttons["文件夹"].tap()
        app.buttons["folder.相册"].tap()
        XCTAssertTrue(app.navigationBars["相册"].waitForExistence(timeout: 5))
        // The newest stands first: blue, green, red.
        let green = app.buttons["media.图 2.png"]
        XCTAssertTrue(green.waitForExistence(timeout: 10))
        green.tap()
        checkPhoto("图 2", "2 / 3", .green)
        let delete = app.buttons["photo.delete"]
        delete.tap()
        answerDeletion("删除 1 个文件？", with: "取消", picture: "67-delete-photo")
        checkPhoto("图 2", "2 / 3", .green)

        delete.tap()
        answerDeletion("删除 1 个文件？", with: "删除")
        checkPhoto("图 1", "2 / 2", .red)
        // The deleted one does not come back beside its neighbours.
        app.swipeRight()
        checkPhoto("图 3", "1 / 2", .blue)
        app.swipeLeft()
        checkPhoto("图 1", "2 / 2", .red)
        keepScreenshot("68-photo-after-deletion")

        delete.tap()
        answerDeletion("删除 1 个文件？", with: "删除")
        checkPhoto("图 3", "1 / 1", .blue)
        delete.tap()
        answerDeletion("删除 1 个文件？", with: "删除")
        XCTAssertTrue(app.buttons["photo.close"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["Prism"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["folder.相册"].waitForNonExistence(timeout: 10))
        XCTAssertFalse(app.navigationBars["相册"].exists)
        XCTAssertEqual(app.alerts.count, 0)
        // The page takes touches again.
        tab("传文件").tap()
        XCTAssertTrue(app.switches["transfer.toggle"].firstMatch.waitForExistence(timeout: 5))
    }

    /// The photo in the viewer by its name, its number and its colour.
    private func checkPhoto(_ name: String, _ number: String, _ colour: UIColor, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[number].waitForExistence(timeout: 10), app.debugDescription, line: line)
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5), app.debugDescription, line: line)
        Thread.sleep(forTimeInterval: 1)
        let middle = CGRect(x: app.frame.midX - 10, y: app.frame.midY - 10, width: 20, height: 20)
        let shown = lightestColour(in: middle)
        var wanted = (red: CGFloat.zero, green: CGFloat.zero, blue: CGFloat.zero)
        colour.getRed(&wanted.red, green: &wanted.green, blue: &wanted.blue, alpha: nil)
        XCTAssertEqual(shown.red, Double(wanted.red), accuracy: 0.3, "\(name): \(shown)", line: line)
        XCTAssertEqual(shown.green, Double(wanted.green), accuracy: 0.3, "\(name): \(shown)", line: line)
        XCTAssertEqual(shown.blue, Double(wanted.blue), accuracy: 0.3, "\(name): \(shown)", line: line)
    }

    /// The next video of the list takes the place of a deleted one, and after the
    /// last the one before it. With the only one left the player closes.
    func testVideosAreDeletedWhereTheyAreWatched() throws {
        let (address, session) = try receiverOfAnEmptyLibrary()
        let video = try longVideo()
        for name in ["甲.mp4", "乙.mp4", "丙.mp4"] {
            let saved = try answer(from: address, upload(name, address, session), body: video)
            XCTAssertTrue(saved.hasPrefix("HTTP/1.1 201"), saved)
        }
        tab("媒体库").tap()
        // The newest stands first: 丙, 乙, 甲.
        let middle = app.buttons["media.乙.mp4"]
        XCTAssertTrue(middle.waitForExistence(timeout: 10))
        middle.tap()
        waitForPlayer()
        askToDeleteTheVideo(picture: "69-player-options-end")
        answerDeletion("删除 1 个文件？", with: "取消", picture: "70-delete-video")
        XCTAssertTrue(app.buttons["player.delete"].exists, "The sheet is gone.")
        // A closed iPhone Duo puts the bar away while the list is pushed up.
        let done = app.buttons["player.settingsDone"]
        for _ in 1...4 where !done.exists { app.swipeDown() }
        done.tap()
        let name = app.staticTexts["player.filename"]
        XCTAssertEqual(name.label, "乙")

        for next in ["甲", "丙"] {
            askToDeleteTheVideo()
            answerDeletion("删除 1 个文件？", with: "删除")
            XCTAssertTrue(waitForLabel(name, next, timeout: 20), "\(name.label) in place of \(next)")
            waitForPlayer()
        }
        // One video has no others to switch to.
        askToDeleteTheVideo()
        XCTAssertFalse(app.buttons["player.queue"].exists)
        answerDeletion("删除 1 个文件？", with: "删除")
        XCTAssertTrue(app.buttons["player.close"].waitForNonExistence(timeout: 15))
        XCTAssertTrue(app.buttons["library.brand"].waitForExistence(timeout: 10))
        for name in ["甲", "乙", "丙"] { XCTAssertFalse(app.buttons["media.\(name).mp4"].exists, name) }
        XCTAssertEqual(app.alerts.count, 0)
        XCTAssertFalse(app.buttons["library.select"].isEnabled, "The library is not empty.")
    }

    /// The row stands at the end of the 更多 sheet.
    private func askToDeleteTheVideo(picture: String? = nil) {
        tapControl(app.buttons["player.options"]) { self.app.buttons["player.settingsDone"].exists }
        let delete = app.buttons["player.delete"]
        revealByScrolling(delete)
        // As far as it goes: a row that has just come up can lie under the edge.
        app.swipeUp()
        if let picture {
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot(picture)
        }
        delete.tap()
    }

    /// Files that are called a video and a picture and are neither, as after a
    /// download that broke off. They arrive in a library of their own, which the
    /// other tests never see.
    func testDamagedFilesSaySoAndLeadBack() throws {
        let (address, session) = try receiverOfAnEmptyLibrary()
        let name = "没有下载完的视频.mp4", picture = "没有下载完的图片.jpg"
        for file in [name, picture] {
            let saved = try answer(from: address, upload(file, address, session), body: Data(count: 60_000))
            XCTAssertTrue(saved.hasPrefix("HTTP/1.1 201"), saved)
        }
        tab("媒体库").tap()
        let row = app.buttons["media.\(name)"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("20-damaged-row")
        row.tap()
        XCTAssertTrue(app.staticTexts["无法打开视频"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 1)
        // An alert in front of it said the same once more.
        XCTAssertFalse(app.alerts.firstMatch.exists)
        keepScreenshot("21-damaged-player")
        app.buttons["player.failure.close"].tap()
        XCTAssertTrue(app.buttons["library.import"].waitForExistence(timeout: 10))
        XCTAssertTrue(row.exists)

        app.buttons["所有图片"].tap()
        let tile = app.buttons["media.\(picture)"]
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        tile.tap()
        XCTAssertTrue(app.buttons["photo.retry"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["无法预览此图片"].exists)
        // It is still damaged, and says so again.
        app.buttons["photo.retry"].tap()
        XCTAssertTrue(app.buttons["photo.retry"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("24-damaged-photo")
        app.buttons["photo.close"].tap()
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
    }

    /// "Open in Prism" in the Files app or a share sheet. A page left open in the
    /// app makes way: the tabs cannot show anything while it is.
    func testWhatAnotherAppOpensIsAnsweredOverAnOpenPage() throws {
        let text = FileManager.default.temporaryDirectory.appendingPathComponent("说明.txt")
        try Data("Prism".utf8).write(to: text)
        defer { try? FileManager.default.removeItem(at: text) }
        app.terminate()
        app.launchArguments += handOverArguments
        app.launch()
        let brand = app.buttons["library.brand"], done = app.buttons["about.done"]
        XCTAssertTrue(brand.waitForExistence(timeout: 15))
        let refused = app.alerts["无法打开文件"]
        func dismissRefusal() {
            refused.buttons["好"].firstMatch.tap()
            expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: refused)
            waitForExpectations(timeout: 10)
        }

        // First with nothing open: this shows that the file reaches the app.
        try handOver(text)
        XCTAssertTrue(refused.waitForExistence(timeout: 20))
        dismissRefusal()

        brand.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        try handOver(text)
        XCTAssertTrue(refused.waitForExistence(timeout: 20), "The open page holds the message back")
        XCTAssertFalse(done.exists)
        keepScreenshot("45-not-a-film")
        dismissRefusal()
        // And the page can be opened again.
        brand.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
    }

    /// The film plays from where it is, over the picture that was open, and is
    /// copied into the library only when asked to.
    func testAFilmFromAnotherAppPlaysOverAnOpenPictureAndCanBeKept() throws {
        let folder = FileManager.default.temporaryDirectory
        let film = folder.appendingPathComponent("外来视频.mp4"), second = folder.appendingPathComponent("另一个.mp4")
        for file in [film, second] { try longVideo().write(to: file) }
        defer { for file in [film, second] { try? FileManager.default.removeItem(at: file) } }
        let (address, session) = try receiverOfAnEmptyLibrary(handOverArguments)
        let picture = app.screenshot().pngRepresentation
        let saved = try answer(from: address, upload("截图.png", address, session), body: picture)
        XCTAssertTrue(saved.hasPrefix("HTTP/1.1 201"), saved)
        tab("媒体库").tap()
        app.buttons["所有图片"].tap()
        app.buttons["media.截图.png"].tap()
        let closePicture = app.buttons["photo.close"]
        XCTAssertTrue(closePicture.waitForExistence(timeout: 10))

        try handOver(film)
        XCTAssertTrue(app.buttons["player.nextFrame"].waitForExistence(timeout: 20), "The open picture holds the film back")
        waitForPlayer()
        stepToPause()
        XCTAssertTrue(app.staticTexts["外来视频"].exists)
        let keep = app.buttons["player.saveExternal"]
        tapControl(app.buttons["player.options"]) { self.app.buttons["player.settingsDone"].exists }
        revealByScrolling(keep)
        keepScreenshot("46-film-from-outside")
        keep.tap()
        expectation(for: NSPredicate(format: "label == %@", "已保存到媒体库"), evaluatedWith: keep)
        waitForExpectations(timeout: 15)
        // To the end of the sheet, where a film of the library can be deleted.
        revealByScrolling(app.buttons["player.openGestureGuide"])
        app.swipeUp()
        XCTAssertFalse(app.buttons["player.delete"].exists, "Another app's film is not Prism's to delete.")

        // Another one takes the place of the first, whose sheet is still open.
        try handOver(second)
        XCTAssertTrue(app.staticTexts["另一个"].waitForExistence(timeout: 20))
        waitForPlayer()
        stepToPause()
        tapControl(app.buttons["player.close"]) { !self.app.buttons["player.nextFrame"].exists }
        XCTAssertFalse(closePicture.exists)
        app.buttons["所有视频"].tap()
        XCTAssertTrue(app.buttons["media.外来视频.mp4"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["media.另一个.mp4"].exists)
    }

    /// Where the app looks for the path of a file that is handed to it.
    private let handOverNote = FileManager.default.temporaryDirectory.appendingPathComponent("handed-over.txt")
    private var handOverArguments: [String] { ["-prism-open-on-return", handOverNote.path] }

    /// Hands a file to the running app, as another app does: Prism leaves the
    /// front and comes back with it. `app.open(_:)` would launch it again, with
    /// nothing open.
    private func handOver(_ file: URL) throws {
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        try file.path.write(to: handOverNote, atomically: true, encoding: .utf8)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
    }

    /// Starts again with an empty library and the receiver switched on.
    private func receiverOfAnEmptyLibrary(_ arguments: [String] = []) throws -> (address: URL, session: String) {
        app.terminate()
        app.launchArguments = ["-prism-empty-library"] + Self.chinese + arguments
        app.launch()
        XCTAssertTrue(app.buttons["library.brand"].waitForExistence(timeout: 15))
        tab("传文件").tap()
        return try startReceiver()
    }

    private func longVideo() throws -> Data {
        let packed = try XCTUnwrap(Data(base64Encoded: Self.longClip, options: .ignoreUnknownCharacters))
        return try (packed as NSData).decompressed(using: .zlib) as Data
    }

    /// Turns the receiver on, on the transfer page, and follows its address to
    /// the page of this session.
    private func startReceiver() throws -> (address: URL, session: String) {
        let toggle = app.switches["transfer.toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.tap()
        let shown = app.descendants(matching: .any)["transfer.address"].firstMatch
        let noNetwork = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "请先让")).firstMatch
        // A slow Simulator lost the tap while the app came back from the home
        // screen. A slower one took ten seconds to act on it.
        let on = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: toggle)
        if XCTWaiter().wait(for: [on], timeout: 8) != .completed, !noNetwork.exists,
           toggle.value as? String != "1" { toggle.tap() }
        if !shown.waitForExistence(timeout: 20), noNetwork.exists {
            throw XCTSkip("This Mac has no network address the receiver could use.")
        }
        let address = try XCTUnwrap(URL(string: shown.label), shown.label)
        let redirect = try answer(from: address, ["GET / HTTP/1.1"])
        XCTAssertTrue(redirect.hasPrefix("HTTP/1.1 302"), redirect)
        let session = try XCTUnwrap(redirect.components(separatedBy: "\r\n").first { $0.hasPrefix("Location: ") })
        return (address, session.replacingOccurrences(of: "Location: ", with: ""))
    }

    /// What the page sends ahead of a file.
    private func upload(_ name: String, folder: String? = nil, _ address: URL, _ session: String) -> [String] {
        func encoded(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "" }
        let place = folder.map { "&folder=" + encoded($0) } ?? ""
        return ["POST \(session)upload?name=\(encoded(name))\(place) HTTP/1.1",
                "Origin: http://\(address.host ?? ""):\(address.port ?? 0)",
                "Content-Type: application/octet-stream", "X-Playit-Upload: 1"]
    }

    /// Where a file that was sent is now, as the receiver says.
    private func nameOfSavedFile(in answer: String) throws -> String {
        let body = try XCTUnwrap(answer.range(of: "\r\n\r\n")).upperBound
        let values = try JSONSerialization.jsonObject(with: Data(answer[body...].utf8)) as? [String: String]
        return try XCTUnwrap(values?["filename"], answer)
    }

    /// Turns the receiver on for a picture and off again. Without a network
    /// address the app says so instead, and there is nothing to picture.
    private func keepRunningReceiver(_ name: String) {
        let toggle = app.switches["transfer.toggle"].firstMatch
        toggle.tap()
        let address = app.descendants(matching: .any)["transfer.address"].firstMatch
        guard address.waitForExistence(timeout: 20) else {
            if app.alerts.firstMatch.exists { app.alerts.buttons.firstMatch.tap() }
            return
        }
        Thread.sleep(forTimeInterval: 0.5)
        keepScreenshot(name)
        toggle.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: address)
        waitForExpectations(timeout: 5)
    }

    /// Sends one request and returns the whole answer; the receiver closes the
    /// connection after it. Plain streams, because URLSession wants HTTPS.
    private func answer(from address: URL, _ lines: [String], body: Data? = nil) throws -> String {
        let host = try XCTUnwrap(address.host), port = try XCTUnwrap(address.port)
        var input: InputStream?, output: OutputStream?
        Stream.getStreamsToHost(withName: host, port: port, inputStream: &input, outputStream: &output)
        let source = try XCTUnwrap(input), sink = try XCTUnwrap(output)
        source.open(); sink.open()
        defer { source.close(); sink.close() }
        var head = lines + ["Host: \(host):\(port)"]
        if let body { head.append("Content-Length: \(body.count)") }
        let request = [UInt8](Data((head.joined(separator: "\r\n") + "\r\n\r\n").utf8) + (body ?? Data()))
        var sent = 0
        while sent < request.count {
            let count = request.withUnsafeBufferPointer { sink.write($0.baseAddress! + sent, maxLength: request.count - sent) }
            guard count > 0 else { break }
            sent += count
        }
        XCTAssertEqual(sent, request.count, "\(String(describing: sink.streamError))")
        var received = Data(), buffer = [UInt8](repeating: 0, count: 65_536)
        while case let count = source.read(&buffer, maxLength: buffer.count), count > 0 {
            received.append(buffer, count: count)
        }
        return String(decoding: received, as: UTF8.self)
    }

    /// Sends the first half of a file in pieces, runs `check` while the rest is
    /// awaited, and drops the connection.
    private func sendHalf(of size: Int, to address: URL, _ lines: [String], while check: () -> Void) throws {
        let host = try XCTUnwrap(address.host), port = try XCTUnwrap(address.port)
        var input: InputStream?, output: OutputStream?
        Stream.getStreamsToHost(withName: host, port: port, inputStream: &input, outputStream: &output)
        let source = try XCTUnwrap(input), sink = try XCTUnwrap(output)
        source.open(); sink.open()
        defer { source.close(); sink.close() }
        let head = lines + ["Host: \(host):\(port)", "Content-Length: \(size)"]
        var waiting = [UInt8](Data((head.joined(separator: "\r\n") + "\r\n\r\n").utf8))
        for _ in 1...10 {
            waiting.append(contentsOf: [UInt8](repeating: 0, count: size / 20))
            while !waiting.isEmpty {
                let count = sink.write(waiting, maxLength: waiting.count)
                guard count > 0 else { return XCTFail("\(String(describing: sink.streamError))") }
                waiting.removeFirst(count)
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        check()
    }

    func testPinchZoomAndResetKeepPausedVideo() {
        openVideo("sample-motion.mp4")
        stepToPause()
        let playPause = app.buttons["player.playPause"]
        let video = app.descendants(matching: .any)["player.video"]
        video.pinch(withScale: 2.5, velocity: 2)
        expectation(for: NSPredicate { _, _ in
            (video.value as? String)?.contains("已放大") == true
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(playPause.label, "播放")
        let reset = app.buttons["player.resetZoom"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        checkTimes(standOnThePicture: true)
        reset.tap()
        expectation(for: NSPredicate { _, _ in
            (video.value as? String)?.contains("完整画面") == true
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(playPause.label, "播放")
        checkTimes(standOnThePicture: false)
    }

    func testScreenSwipeSeeksBothWaysAndPreservesPause() {
        openVideo("sample-motion.mp4")
        stepToPause()
        rewindToStart()
        let playPause = app.buttons["player.playPause"]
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
        stepToPause()
        rewindToStart()
        let playPause = app.buttons["player.playPause"]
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
        if playPause.label == "播放" { tapControl(playPause) { playPause.label == "暂停" } }
        let close = app.buttons["player.close"]
        expectation(for: NSPredicate(format: "isEnabled == false"), evaluatedWith: close)
        waitForExpectations(timeout: 6)
        let video = app.descendants(matching: .any)["player.video"]
        let start = video.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.43))
        let end = video.coordinate(withNormalizedOffset: CGVector(dx: 0.60, dy: 0.43))
        start.press(forDuration: 0.05, thenDragTo: end)
        expectation(for: NSPredicate(format: "label == %@", "暂停"), evaluatedWith: playPause)
        waitForExpectations(timeout: 15)
        XCTAssertFalse(app.descendants(matching: .any)["player.screenSeekPreview"].exists)
        XCTAssertFalse(app.staticTexts["player.fastPlayback"].exists)
    }

    func testGestureGuideOpensFromOptionsAndReturnsToPausedVideo() {
        openVideo("sample-motion.mp4")
        pausePlayback()
        let playPause = app.buttons["player.playPause"]
        let hasLandscapeButton = app.buttons["player.fullscreenToggle"].exists
        // At a corner of the round button. A touch there went to the picture, and
        // that hid the controls.
        app.buttons["player.options"].coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.9)).tap()
        let entry = app.buttons["player.openGestureGuide"]
        revealByScrolling(entry)
        entry.tap()
        XCTAssertTrue(app.navigationBars["操作手势"].waitForExistence(timeout: 5))
        let items = app.descendants(matching: .any)
        XCTAssertTrue(items["player.gestureGuide.seek"].firstMatch.exists)
        // Above the row about the lock, but only where the player has the button.
        // A wide screen never does.
        revealByScrolling(items["player.gestureGuide.lock"].firstMatch)
        XCTAssertEqual(items["player.gestureGuide.landscape"].firstMatch.exists, hasLandscapeButton)
        revealByScrolling(items["player.gestureGuide.capture"].firstMatch)
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("12b-gesture-guide-end")
        let done = app.buttons["player.gestureGuide.done"]
        // A closed iPhone Duo is low, and iOS 27.3 takes the bar away there while
        // a list moves up. It comes back when the list moves down.
        if !done.exists { page.swipeDown() }
        XCTAssertTrue(done.waitForExistence(timeout: 3), "The bar did not come back")
        done.tap()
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
                tapControl(close) { !close.exists }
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
        stepToPause()
        let playPause = app.buttons["player.playPause"]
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

    /// The speed itself is checked in TemporaryPlaybackStateTests: a press here
    /// returns only once the finger lifts, and 3 seconds of video are too
    /// short to tell 2× from 3× by the clock on a busy Simulator.
    func testLongPressSpeedChoiceIsKeptAndTheHoldStillRestores() {
        openVideo("sample-motion.mp4")
        stepToPause()
        rewindToStart()
        let holdSpeed = app.buttons["player.holdSpeed"]
        tapControl(app.buttons["player.options"]) { holdSpeed.exists }
        XCTAssertTrue(shows(holdSpeed, "2×"), "2× is the default")
        XCTAssertGreaterThanOrEqual(holdSpeed.frame.height, 44, "The row opens its menu wherever it is touched")
        holdSpeed.tap()
        let triple = app.buttons["3×"].firstMatch
        XCTAssertTrue(triple.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        keepScreenshot("hold-speed-menu")
        triple.tap()
        expectation(for: NSPredicate { _, _ in self.shows(holdSpeed, "3×") }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        app.buttons["player.settingsDone"].tap()

        let playPause = app.buttons["player.playPause"]
        let clock = app.staticTexts["player.currentTime"]
        let before = seconds(clock.label)
        let video = app.descendants(matching: .any)["player.video"]
        video.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.9)
        expectation(for: NSPredicate { _, _ in
            self.seconds(clock.label) > before + 0.2 && playPause.label == "播放"
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.staticTexts["player.fastPlayback"].exists)
        XCTAssertEqual(app.buttons["player.rate"].value as? String, "1×")

        tapControl(app.buttons["player.options"]) { holdSpeed.exists }
        XCTAssertTrue(shows(holdSpeed, "3×"), "The choice is kept")
        app.buttons["player.settingsDone"].tap()
    }

    /// A drag that begins on a row with a menu moves the list like one from any
    /// other row, even when the finger rests there first.
    func testADragFromARowWithAMenuMovesTheList() {
        openVideo("sample-motion.mp4")
        stepToPause()
        let holdSpeed = app.buttons["player.holdSpeed"]
        tapControl(app.buttons["player.options"]) { holdSpeed.exists }
        Thread.sleep(forTimeInterval: 1)
        let before = holdSpeed.frame.minY
        holdSpeed.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.3, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(app.buttons["3×"].exists, "The drag opened the menu")
        XCTAssertTrue(!holdSpeed.exists || holdSpeed.frame.minY < before - 40, "The drag did not move the list")
        app.buttons["player.settingsDone"].tap()
    }

    /// A row that opens a menu gives its choice as its value.
    private func shows(_ picker: XCUIElement, _ choice: String) -> Bool {
        (picker.value as? String)?.contains(choice) == true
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
        if playPause.label == "播放" { tapControl(playPause) { playPause.label == "暂停" } }
        let close = app.buttons["player.close"]
        expectation(for: NSPredicate(format: "isEnabled == false"), evaluatedWith: close)
        waitForExpectations(timeout: 6)
        // The time goes with the controls, and without a notch its room does too.
        // The controls leapt up into it while they faded.
        let edges = ["player.close", "player.options", "player.timeline"].map { app.descendants(matching: .any)[$0].firstMatch }
        let hidden = edges.map(\.frame)
        let video = app.descendants(matching: .any)["player.video"]
        video.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: close)
        waitForExpectations(timeout: 5)
        for (control, place) in zip(edges, hidden) {
            XCTAssertEqual(control.frame.minX, place.minX, accuracy: 1, "\(control) moved while it faded")
            XCTAssertEqual(control.frame.minY, place.minY, accuracy: 1, "\(control) moved while it faded")
            XCTAssertEqual(control.frame.width, place.width, accuracy: 1, "\(control) moved while it faded")
        }
        XCTAssertEqual(playPause.label, "暂停")
    }

    func testPausedControlsRemainVisibleBeyondAutoHideDelay() {
        openVideo("sample-motion.mp4")
        stepToPause()
        let close = app.buttons["player.close"]
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == false"), object: close)
        hidden.isInverted = true
        wait(for: [hidden], timeout: 3.5)
        XCTAssertTrue(app.buttons["player.nextFrame"].isEnabled)
    }

    func testCurrentListSwitchesVideosAndKeepsSearch() {
        let search = searchField
        search.tap()
        search.typeText("sample-")
        let motion = app.buttons["media.sample-motion.mp4"]
        XCTAssertTrue(motion.waitForExistence(timeout: 10))
        motion.tap()
        let queue = app.buttons["player.queue"]
        tapControl(app.buttons["player.options"]) { queue.exists }
        queue.tap()
        XCTAssertTrue(app.navigationBars["当前列表"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["player.queue.sample-still.png"].exists)
        app.buttons["player.queue.sample-portrait.mov"].tap()
        let filename = app.staticTexts["player.filename"]
        expectation(for: NSPredicate(format: "label == %@", "sample-portrait"), evaluatedWith: filename)
        waitForExpectations(timeout: 15)
        let close = app.buttons["player.close"]
        tapControl(close) { !close.exists }
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "sample-")
    }

    func testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo() {
        openVideo("sample-motion.mp4")
        let capture = app.buttons["player.captureFrame"]
        tapControl(app.buttons["player.options"]) { capture.exists }
        capture.tap()
        XCTAssertTrue(app.buttons["player.frame.saveFiles"].waitForExistence(timeout: 15))
        app.buttons["player.frame.done"].tap()
        let playPause = app.buttons["player.playPause"]
        // On a slow Simulator the sheet took more than 5 seconds to go.
        expectation(for: NSPredicate(format: "label == %@", "播放"), evaluatedWith: playPause)
        waitForExpectations(timeout: 15)
    }

    /// A portrait video stored sideways: 看清 and a saved frame are upright.
    /// The Simulator reads these frames from the decoder and turns them itself
    /// (devices read the GPU's picture, already turned). The 看清 screenshot is
    /// kept for checking by eye.
    func testRotatedVideoGivesUprightFrames() {
        openVideo("sample-rotated.mov")
        pausePlayback()
        let clear = app.buttons["player.clearView"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        // 看清 is remembered, so a previous run may have left it on.
        if clear.isSelected { clear.tap() }
        clear.tap()
        XCTAssertTrue(clear.isSelected)
        Thread.sleep(forTimeInterval: 2)
        keepScreenshot("rotated-clear-view")
        // An iPad is wider than the picture, and the end of the times beside it.
        if UIDevice.current.userInterfaceIdiom == .phone { checkTimes(standOnThePicture: true) }
        clear.tap()
        XCTAssertFalse(clear.isSelected)
        let quickCapture = app.buttons["player.quickCapture"]
        XCTAssertTrue(quickCapture.waitForExistence(timeout: 10))
        quickCapture.tap()
        let picture = app.images["保存的画面"]
        XCTAssertTrue(picture.waitForExistence(timeout: 15))
        XCTAssertGreaterThan(picture.frame.height, picture.frame.width, "The saved frame is upright")
        // It leaves room for both rows of buttons.
        XCTAssertTrue(app.buttons["player.frame.savePhotos"].isHittable)
        XCTAssertTrue(app.buttons["player.frame.saveFiles"].isHittable)
        keepScreenshot("rotated-saved-frame")
        app.buttons["player.frame.done"].tap()
        XCTAssertTrue(quickCapture.waitForExistence(timeout: 5))
    }

    func testPausedQuickCaptureOpensFrameSheet() {
        openVideo("sample-motion.mp4")
        pausePlayback()
        app.buttons["player.nextFrame"].tap()
        let quickCapture = app.buttons["player.quickCapture"]
        XCTAssertTrue(quickCapture.waitForExistence(timeout: 10))
        quickCapture.tap()
        XCTAssertTrue(app.buttons["player.frame.saveFiles"].waitForExistence(timeout: 15))
        app.buttons["player.frame.done"].tap()
        XCTAssertTrue(quickCapture.waitForExistence(timeout: 5))
    }

    /// iOS asks once whether Prism may add to Photos. After a no, the sheet says
    /// so next to the button and leads to Settings.
    func testRefusedPhotosAccessLeadsToSettings() {
        app.terminate()
        app.resetAuthorizationStatus(for: .photos)
        app.launch()
        openVideo("sample-motion.mp4")
        stepToPause()
        let quickCapture = app.buttons["player.quickCapture"]
        XCTAssertTrue(quickCapture.waitForExistence(timeout: 10))
        quickCapture.tap()
        let save = app.buttons["player.frame.savePhotos"]
        XCTAssertTrue(save.waitForExistence(timeout: 15))
        save.tap()
        // The system asks in its own language.
        let refuse = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@ OR label == %@", "Don", "不允许")).firstMatch
        if refuse.waitForExistence(timeout: 10) {
            // A tap while the question is still coming up is lost.
            for _ in 0..<3 where refuse.exists {
                refuse.tap()
                _ = refuse.waitForNonExistence(timeout: 3)
            }
        }
        let settings = app.buttons["player.frame.openSettings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        XCTAssertLessThan(settings.frame.minY, app.buttons["player.frame.saveFiles"].frame.minY)
        keepScreenshot("18-photos-refused")
        settings.tap()
        XCTAssertTrue(XCUIApplication(bundleIdentifier: "com.apple.Preferences").wait(for: .runningForeground, timeout: 15))
    }

    func testRateChipChangesSpeedInPlace() {
        openVideo("sample-motion.mp4")
        let rate = app.buttons["player.rate"]
        XCTAssertTrue(rate.waitForExistence(timeout: 5))
        XCTAssertEqual(rate.value as? String, "1×")
        let faster = app.buttons["player.rate.1.5×"]
        tapControl(rate) { faster.exists }
        faster.tap()
        expectation(for: NSPredicate(format: "value == %@", "1.5×"), evaluatedWith: rate)
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: faster)
        waitForExpectations(timeout: 5)
    }

    func testABEditorSetsAnIntervalWithoutReopeningTheSheet() {
        openVideo("sample-motion.mp4")
        stepToPause()
        rewindToStart()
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
        expectation(for: NSPredicate { _, _ in (pointB.value as? String)?.contains("秒") == true }, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
        touchBeside(app.buttons["player.clearABLoop"])
        expectation(for: NSPredicate(format: "value == %@", "未设置"), evaluatedWith: pointA)
        waitForExpectations(timeout: 5)
        touchBeside(app.buttons["player.abDone"])
        XCTAssertTrue(pointA.waitForNonExistence(timeout: 5))
    }

    func testVerticalSwipeSwitchesVideosInTheCurrentList() {
        let search = searchField
        search.tap()
        search.typeText("sample-")
        let motion = app.buttons["media.sample-motion.mp4"]
        XCTAssertTrue(motion.waitForExistence(timeout: 10))
        motion.tap()
        waitForPlayer()
        swipeToAnotherVideo()
    }

    /// The open video can be the last of its list: then the other way. Its name
    /// tells, not the notice about that, which is gone again after a moment and
    /// was missed on a machine that took a minute for the swipe.
    private func swipeToAnotherVideo() {
        let filename = app.staticTexts["player.filename"]
        let another = NSPredicate(format: "label != %@", filename.label)
        let video = app.descendants(matching: .any)["player.video"]
        video.swipeUp()
        let upwards = XCTNSPredicateExpectation(predicate: another, object: filename)
        if XCTWaiter().wait(for: [upwards], timeout: 5) == .completed { return }
        video.swipeDown()
        expectation(for: another, evaluatedWith: filename)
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
        waitForPlayer()
        pausePlayback()
        app.buttons["player.nextFrame"].tap() // Paused: the frame is shown from the inspection picture.
        let clear = app.buttons["player.clearView"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        if clear.isSelected { clear.tap() }
        XCTAssertFalse(clear.isSelected)
        clear.tap()
        XCTAssertTrue(clear.isSelected)
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot("clear-view-on")

        swipeToAnotherVideo()
        // The next video plays and its controls hide; paused, they stay. Until
        // it plays, its button already says 播放.
        waitForPlayer()
        pausePlayback()
        let switched = app.buttons["player.clearView"]
        XCTAssertTrue(switched.waitForExistence(timeout: 5))
        XCTAssertTrue(switched.isSelected, "看清 stays on in the next video")
        switched.tap()
        XCTAssertFalse(switched.isSelected)
    }

    private var searchField: XCUIElement { app.searchFields.firstMatch }

    /// A tab by its title. iPadOS shows the tabs at the top of the screen,
    /// where they may not be listed as a tab bar.
    private func tab(_ title: String) -> XCUIElement {
        let bar = app.tabBars.buttons[title]
        return bar.exists ? bar : app.buttons[title].firstMatch
    }

    /// A row has a button for what can be done with its file. In the grid, with
    /// which an iPad begins, that takes a long press.
    private func showRows() {
        let layout = app.buttons["library.toggleLayout"]
        XCTAssertTrue(layout.waitForExistence(timeout: 5))
        if app.scrollViews["library.videoGrid"].exists { layout.tap() }
    }

    /// Answers the question before something is deleted. By the button's title:
    /// some releases of iOS 26 drop the identifiers of an alert's buttons, and
    /// others list each button twice, nested.
    private func answerDeletion(_ question: String, with answer: String, picture: String? = nil) {
        let alert = app.alerts[question]
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "\(question): \(app.debugDescription)")
        if let picture {
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot(picture)
        }
        alert.buttons[answer].firstMatch.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: alert)
        waitForExpectations(timeout: 10)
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

    /// Back from the page with this title. An iPhone Duo shows the back button
    /// among those at the side of the screen, not in the bar with the title.
    private func goBack(from title: String) { goBack(in: app.navigationBars[title]) }

    private func goBack(in bar: XCUIElement) {
        let back = [bar.buttons["BackButton"], app.buttons["BackButton"]].map(\.firstMatch).first { $0.exists }
        // Systems before iOS 26 give it no name, but it is the first in the bar.
        (back ?? bar.buttons.firstMatch).tap()
    }

    /// Opens or closes a folding phone: 0 is closed and `.pi` open. The
    /// interface for it came with Xcode 27.1, so it is looked up by its name.
    @discardableResult
    private func setHinge(_ angle: Double) -> Bool {
        let device = XCUIDevice.shared
        guard device.responds(to: NSSelectorFromString("hinge")),
              let hinge = device.value(forKey: "hinge") as? NSObject else { return false }
        hinge.setValue(angle, forKey: "angle")
        return true
    }

    /// An iPhone app is told that it runs on an iPhone, on an iPad too.
    private static let onIPad = UIDevice.current.model.hasPrefix("iPad")
        || ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"]?.hasPrefix("iPad") == true

    /// An iPad with iPadOS 27 puts a button for turning it into the window of an
    /// iPhone app that was built with the iOS 27 SDK, and does not let the app
    /// turn it.
    private static var systemTurnsTheWindow: Bool {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { return onIPad }
        #endif
        return false
    }

    /// What the app fills. An iPad shows an iPhone app in the middle of its
    /// screen, and the app says that it begins at the screen's corner: what is
    /// measured from there lies beside it.
    private var page: XCUIElement { Self.onIPad ? app.windows.firstMatch : app }

    /// `screen` takes the whole screen instead of the app's window.
    private func keepScreenshot(_ name: String, screen: Bool = false) {
        // What stands around the app on an iPad, and over it, belongs in the picture.
        let shot = XCTAttachment(screenshot: screen || Self.onIPad ? XCUIScreen.main.screenshot() : app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        if auditsPages { audit(name) }
    }

    /// What XCTest's own audit finds on the page: controls without a name or
    /// too small to tap, text that is cut off or hard to read.
    private func audit(_ page: String) {
        var found: [String] = []
        do {
            try app.performAccessibilityAudit { issue in
                var element = "-"
                if let subject = issue.element, subject.exists {
                    element = "type \(subject.elementType.rawValue) “\(subject.label)” \(subject.identifier) \(subject.frame)"
                }
                found.append("\(issue.compactDescription) | \(element) | \(issue.detailedDescription)")
                return true
            }
        } catch {
            found.append("The audit stopped: \(error)")
        }
        // The audit only names controls below some 20 points.
        func findSmall(in element: XCUIElementSnapshot, inBar: Bool) {
            let size = element.frame.size, controls: [XCUIElement.ElementType] = [.button, .link, .switch, .slider]
            if controls.contains(element.elementType), min(size.width, size.height) < 43.5, element.frame.maxX > 0,
               !element.frame.isEmpty {
                found.append("Below 44 points | type \(element.elementType.rawValue) “\(element.label)” "
                             + "\(element.identifier) \(element.frame)")
                // The app's own identifiers have a point in them, the system's
                // ("SheetGrabber") do not. From iOS 26 a half-open sheet is
                // drawn at 96 percent, which makes 42 points of 44.
                if element.elementType == .button, !inBar, element.identifier.contains("."),
                   min(size.width, size.height) < 42 {
                    smallButtons.append("\(page): \(element.identifier) \(element.frame)")
                }
            }
            for child in element.children {
                findSmall(in: child, inBar: inBar || element.elementType == .navigationBar)
            }
        }
        if let everything = try? app.snapshot() { findSmall(in: everything, inBar: false) }
        found.forEach { print("AUDIT \(page): \($0)") }
        let report = XCTAttachment(string: found.joined(separator: "\n"))
        report.name = "audit-" + page
        report.lifetime = .keepAlways
        add(report)
    }

    /// The audit's look at Dynamic Type goes through the text sizes while the
    /// app runs, as Control Center does. What it finds is read elsewhere.
    private func showOtherTextSizes() {
        try? app.performAccessibilityAudit(for: .dynamicType) { _ in true }
    }

    /// Pictures of what is gone once the finger is lifted. The gesture keeps
    /// this thread busy, so another one takes them. Four are kept, and of a bar
    /// that comes or goes sixteen, one close after the other.
    private func keepScreenshots(_ name: String, closely: Bool = false, during gesture: () -> Void) {
        let camera = Camera(pause: closely ? 0.02 : 0.3), most = closely ? 16 : 4
        camera.start()
        gesture()
        let pictures = camera.stop()
        let step = max(1, (pictures.count + most - 1) / most)
        for (index, picture) in pictures.enumerated() where index % step == 0 {
            let shot = XCTAttachment(screenshot: picture)
            shot.name = "\(name)-\(index / step + 1)"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }

    /// How bright an element is on the screen, from 0 to 1: its brightest part, and
    /// the part halfway between the dark and the light ones. An icon almost as dark
    /// as the bar still exists and can be tapped.
    private func brightness(of element: XCUIElement) -> (brightest: Double, median: Double) {
        guard let image = element.screenshot().image.cgImage else { return (0, 0) }
        let pixels = self.pixels(of: image)
        let values = pixels.indices.filter { $0 % 4 != 3 }.map { pixels[$0] }.sorted()
        guard let brightest = values.last else { return (0, 0) }
        return (Double(brightest) / 255, Double(values[values.count / 2]) / 255)
    }

    /// Four bytes for each pixel: red, green, blue and one that says nothing.
    private func pixels(of image: CGImage) -> [UInt8] {
        // A whole screen is made smaller first: all of its pixels take seconds.
        let scale = min(1, 200 / Double(max(image.width, image.height)))
        let width = max(1, Int(Double(image.width) * scale)), height = max(1, Int(Double(image.height) * scale))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? pixels : []
    }

    /// Selects all of the library's videos and leaves the selection again. The
    /// bar's count stays in one line in every language ("5 éléments
    /// sélectionnés" stood in pieces), and its buttons stay where they are while
    /// the number and the words change.
    private func selectEverything(_ name: String, screen: Bool = false) {
        let done = app.buttons["library.select"], all = app.buttons["selection.all"]
        let tabsMakeRoom = tabsAreBelow
        done.tap()
        XCTAssertTrue(all.waitForExistence(timeout: 5), name)
        Thread.sleep(forTimeInterval: 1)
        // One bar at the bottom, not two.
        if tabsMakeRoom { XCTAssertFalse(tabsAreBelow, "\(name): the tabs stayed below the bar of the selection") }
        let row = all.frame.midY
        all.tap()
        Thread.sleep(forTimeInterval: 0.5)
        keepScreenshot(name, screen: screen)
        XCTAssertLessThan(app.buttons["selection.review"].frame.height, 60, "\(name): the count stands in pieces")
        XCTAssertEqual(all.frame.midY, row, accuracy: 4, "\(name): the buttons moved")
        done.tap()
        if tabsMakeRoom { waitForTabs(below: true, "after the selection of \(name)") }
    }

    /// Whether the tabs are at the bottom of the screen. An iPad has them at the
    /// top, and an iPhone Duo at one side while it is wider than high.
    private var tabsAreBelow: Bool {
        let bar = app.tabBars.firstMatch, tab = bar.buttons.firstMatch
        guard bar.exists, tab.exists, tab.isHittable else { return false }
        return bar.frame.width > bar.frame.height && tab.frame.midY > page.frame.midY
    }

    /// Turns the setting on or off the way a person does, in the simulator's own
    /// Settings, which are in English.
    private func reduceTransparency(_ isOn: Bool) {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.terminate()
        settings.launch()
        let toggle = settings.switches["Reduce Transparency"].firstMatch
        for title in ["Accessibility", "Display & Text Size"] where !toggle.exists {
            let row = settings.staticTexts[title].firstMatch
            _ = row.waitForExistence(timeout: 5)
            for _ in 0..<4 where !(row.exists && row.isHittable) { settings.swipeUp(velocity: .slow) }
            row.tap()
        }
        _ = toggle.waitForExistence(timeout: 5)
        for _ in 0..<4 where !(toggle.exists && toggle.isHittable) { settings.swipeUp(velocity: .slow) }
        let wanted = isOn ? "1" : "0"
        if toggle.value as? String != wanted {
            // The row's middle is its title, which does nothing.
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertEqual(toggle.value as? String, wanted, "Reduce Transparency could not be turned \(isOn ? "on" : "off")")
    }

    /// Waits until the tabs are at the bottom of the screen, or are not.
    private func waitForTabs(below: Bool, _ when: String) {
        // On a busy machine one look at the bar takes four seconds.
        let end = Date(timeIntervalSinceNow: 12)
        while tabsAreBelow != below, Date() < end { Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertEqual(tabsAreBelow, below, "The tabs are \(below ? "not " : "")at the bottom \(when).")
    }

    /// The library's own controls begin and end where the system's search field
    /// does, on every device. Where the page is wide or low the sort menu stands
    /// beside the categories and is the last of them.
    private func checkHeaderEndsWithTheSearchField() {
        let search = searchField.frame
        let categories = app.segmentedControls["library.category"].frame, sort = app.buttons["library.sort"].frame
        XCTAssertEqual(categories.minX, search.minX, accuracy: 1)
        let last = abs(sort.midY - categories.midY) < 8 ? sort : categories
        XCTAssertEqual(last.maxX, search.maxX, accuracy: 2)
    }

    /// In one row with the categories, the layout button and the sort menu take
    /// touches from the top of it to a little below it. Above it they would be in
    /// the system's bar, where a touch opened the search.
    private func checkSortStandsBesideCategories(_ name: String = "") {
        let categories = app.segmentedControls["library.category"].frame
        let layout = app.buttons["library.toggleLayout"].frame, sort = app.buttons["library.sort"].frame
        XCTAssertLessThan(categories.maxX, layout.minX, name)
        for control in [layout, sort] {
            XCTAssertEqual(control.minY, categories.minY, accuracy: 3, name)
            XCTAssertGreaterThanOrEqual(control.height, 43.5, name)
        }
    }

    /// Paused, the times in the player begin and end with the progress bar. Over
    /// the picture they stand in dark shapes that do so, 10 points further in.
    private func checkTimes(standOnThePicture: Bool) {
        let bar = app.descendants(matching: .any)["player.timeline"].firstMatch.frame
        let inset: CGFloat = standOnThePicture ? 10 : 0
        XCTAssertEqual(app.staticTexts["player.currentTime"].frame.minX, bar.minX + inset, accuracy: 1)
        XCTAssertEqual(app.staticTexts["player.duration"].frame.maxX, bar.maxX - inset, accuracy: 1)
    }

    /// The blue line at the foot of a thumbnail in the list, as long as the part
    /// of the video that has been watched: here more than a third and less than
    /// three quarters.
    private func checkWatchedLine(of row: XCUIElement) {
        guard !app.scrollViews["library.videoGrid"].exists else { return }
        // The thumbnail is 96 by 64 points, and the line 3 points high.
        func line(_ share: CGFloat) -> CGRect {
            CGRect(x: row.frame.minX + 96 * share, y: row.frame.midY + 30, width: 2, height: 1)
        }
        let watched = lightestColour(in: line(0.3)), rest = lightestColour(in: line(0.8))
        XCTAssertGreaterThan(watched.blue, 0.85, "No line where the video was watched: \(watched)")
        XCTAssertLessThan(rest.blue, 0.5, "The line goes on after the watched part: \(rest)")
    }

    /// The lightest colour in a part of the screen, each part of it from 0 to 1.
    private func lightestColour(in area: CGRect) -> (red: Double, green: Double, blue: Double) {
        let picture = (Self.onIPad ? XCUIScreen.main.screenshot() : app.screenshot()).image
        guard let screen = picture.cgImage else { return (0, 0, 0) }
        let scale = Self.onIPad ? picture.scale : CGFloat(screen.width) / app.frame.width
        let part = CGRect(x: area.minX * scale, y: area.minY * scale, width: area.width * scale, height: area.height * scale)
        guard let image = screen.cropping(to: part.integral) else { return (0, 0, 0) }
        let pixels = self.pixels(of: image)
        var lightest = (red: 0.0, green: 0.0, blue: 0.0)
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let red = Double(pixels[index]) / 255, green = Double(pixels[index + 1]) / 255
            let blue = Double(pixels[index + 2]) / 255
            if red + green + blue > lightest.red + lightest.green + lightest.blue { lightest = (red, green, blue) }
        }
        return lightest
    }

    /// A finger lands beside the symbol or the word of a button as often as on
    /// it, and all of the 44 points around its middle are to take it.
    private func touchBeside(_ button: XCUIElement) {
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .withOffset(CGVector(dx: -19, dy: -19)).tap()
    }

    /// The same for a button that goes away on its own: `frame` is where it was
    /// found, and the touch does not look for it again.
    private func touchBeside(_ frame: CGRect) {
        let corner = page.frame.origin
        page.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX - corner.x - 19, dy: frame.midY - corner.y - 19)).tap()
    }

    /// Takes a picture of a sheet, or of a bar in the player, and closes it.
    private func keepSheet(_ name: String, closedBy identifier: String) {
        let close = app.buttons[identifier]
        guard close.waitForExistence(timeout: 15) else { return XCTFail("\(name) did not open") }
        Thread.sleep(forTimeInterval: 1)
        keepScreenshot(name)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 8), "\(name) did not close")
    }

    /// A field higher than the room the bar gave it exists too, but iOS 27.0
    /// drew neither the icon nor the text in it.
    private func checkSearchFieldShowsItsPrompt(_ name: String) {
        XCTAssertGreaterThan(brightness(of: searchField).brightest, 0.3, "\(name): the search field is empty")
    }

    private func enableLooping() {
        let endAction = app.buttons["player.endAction"]
        tapControl(app.buttons["player.options"]) { endAction.exists }
        endAction.tap()
        let loop = app.buttons["单条循环"]
        XCTAssertTrue(loop.waitForExistence(timeout: 5))
        loop.tap()
        app.buttons["player.settingsDone"].tap()
    }

    /// Pauses, and leaves the controls showing. Playing, the controls hide 3
    /// seconds after the last touch, and on a slow Simulator a tap aimed at 暂停
    /// can land just after that: it then only shows them again.
    private func pausePlayback() {
        let playPause = app.buttons["player.playPause"]
        for _ in 0..<4 {
            if playPause.label == "播放" { break }
            showControls()
            playPause.tap()
            _ = waitForLabel(playPause, "播放", timeout: 3)
        }
        XCTAssertEqual(playPause.label, "播放", "The video did not pause")
        showControls()
    }

    /// Paused before its first frame came, a video still shows its cover, which
    /// is a picture from the first second, and offers no frame to save.
    private func waitForFirstFrame() {
        XCTAssertTrue(app.buttons["player.quickCapture"].waitForExistence(timeout: 20), "The first frame did not come")
        Thread.sleep(forTimeInterval: 1)
    }

    /// Pauses with a step to the next frame, repeated like `tapControl`.
    private func stepToPause() {
        let playPause = app.buttons["player.playPause"]
        let next = app.buttons["player.nextFrame"]
        for _ in 0..<3 {
            showControls()
            next.tap()
            if waitForLabel(playPause, "播放", timeout: 5) { return }
        }
        XCTFail("The frame step did not pause the video")
    }

    /// Taps a player control until `done`: a tap that lands just after the
    /// controls hide only shows them again.
    private func tapControl(_ control: XCUIElement, until done: @escaping () -> Bool) {
        for _ in 0..<3 {
            showControls()
            // From iPadOS 26 on a window is moved by its top. The runner keeps clear
            // of that and touches the lower corner of a button there, where a finger
            // touches the middle.
            if Self.onIPad {
                control.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            } else {
                control.tap()
            }
            let effect = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in done() }, object: nil)
            if XCTWaiter().wait(for: [effect], timeout: 8) == .completed { return }
        }
        XCTFail("Tapping \(control) had no effect")
    }

    /// Shows the player controls if they have hidden. Hidden, they are
    /// disabled: XCUITest still lists them, and as hittable, but a tap on one
    /// lands on the picture, which only shows them.
    private func showControls() {
        let close = app.buttons["player.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        let picture = app.descendants(matching: .any)["player.video"]
        for _ in 0..<3 {
            if close.isEnabled { return }
            picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: close)
            _ = XCTWaiter().wait(for: [shown], timeout: 3)
        }
        XCTAssertTrue(close.isEnabled, "The player controls did not show")
    }

    private func waitForLabel(_ element: XCUIElement, _ label: String, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label),
                                                    object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Lists and forms create rows lazily; expand or scroll the sheet until the
    /// row exists. The app says that it begins at the screen's corner even when
    /// its window does not, so a swipe across it misses a sheet in there.
    private func revealByScrolling(_ element: XCUIElement, in window: XCUIElement? = nil) {
        var attempts = 0
        let window = window ?? (Self.onIPad ? page : nil)
        // A sheet of the largest text is several screens long.
        while !element.waitForExistence(timeout: 1.5) && attempts < 8 {
            if let window {
                window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
                    .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
            } else {
                app.swipeUp()
            }
            attempts += 1
        }
        XCTAssertTrue(element.exists)
    }

    /// An iPad puts buttons of its own into the window of an iPhone app: from
    /// iPadOS 26 on into its top corner, from iPadOS 27 on two more into the lower
    /// right one. They lay on the player's back button, on the end of the tabs, on
    /// 移动 and 删除 while selecting and on the last row of a page, and took the
    /// touches meant for these.
    func testControlsAreClearOfTheButtonsInAnIPadsWindow() throws {
        guard Self.onIPad, #available(iOS 26.0, *) else { throw XCTSkip("Only an iPad's windows have buttons.") }
        let motion = app.buttons["media.sample-motion.mp4"].firstMatch
        let select = app.buttons["library.select"], all = app.buttons["selection.all"]
        let move = app.navigationBars["移动到文件夹"], playPause = app.buttons["player.playPause"]
        let guide = app.buttons["player.openGestureGuide"], done = app.buttons["player.gestureGuide.done"]
        let lastWords = app.descendants(matching: .any)["player.gestureGuide.capture"].firstMatch
        func tapMiddle(_ control: XCUIElement) {
            control.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        func scrollToEnd(_ last: XCUIElement) {
            revealByScrolling(last)
            for _ in 0..<2 {
                page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                    .press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)))
            }
            Thread.sleep(forTimeInterval: 1)
        }
        for (name, side) in [("upright", UIDeviceOrientation.portrait), ("on-its-side", .landscapeLeft)] {
            XCUIDevice.shared.orientation = side
            Thread.sleep(forTimeInterval: 2)
            XCTAssertTrue(motion.waitForExistence(timeout: 10), name)
            keepScreenshot("corner-\(name)-0-library")
            tab("传文件").coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.7)).tap()
            XCTAssertTrue(app.switches["transfer.toggle"].firstMatch.waitForExistence(timeout: 5),
                          "\(name): 传文件 was covered")
            tab("媒体库").tap()
            select.tap()
            motion.tap()
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("corner-\(name)-1-selecting")
            tapMiddle(app.buttons["selection.move"])
            XCTAssertTrue(move.waitForExistence(timeout: 5), "\(name): 移动 was covered")
            move.buttons["取消"].tap()
            XCTAssertTrue(move.waitForNonExistence(timeout: 5), name)
            tapMiddle(app.buttons["selection.delete"])
            answerDeletion("删除 1 个文件？", with: "取消")
            tapMiddle(all)
            XCTAssertEqual(all.label, "取消全选", "\(name): 全选 was covered")
            select.tap()

            motion.tap()
            waitForPlayer()
            // A step to the next frame pauses.
            tapControl(app.buttons["player.nextFrame"]) { playPause.label == "播放" }
            Thread.sleep(forTimeInterval: 1)
            keepScreenshot("corner-\(name)-2-player")

            // The end of a page in a sheet: a finger at the right end of the last
            // row, and the last words of the longest page.
            app.buttons["player.options"].tap()
            scrollToEnd(guide)
            keepScreenshot("corner-\(name)-3-options-end")
            let window = page.frame
            page.coordinate(withNormalizedOffset: CGVector(dx: 1 - 44 / window.width,
                                                           dy: (guide.frame.midY - window.minY) / window.height)).tap()
            XCTAssertTrue(done.waitForExistence(timeout: 5), "\(name): 操作手势 was covered")
            scrollToEnd(lastWords)
            keepScreenshot("corner-\(name)-4-guide-end")
            if Self.systemTurnsTheWindow {
                XCTAssertLessThanOrEqual(lastWords.frame.maxY, page.frame.maxY - (side == .portrait ? 68 : 133),
                                         "\(name): The end of the guide was covered")
            }
            if !done.exists { page.swipeDown() }
            done.tap()
            XCTAssertTrue(done.waitForNonExistence(timeout: 5), name)

            let close = app.buttons["player.close"]
            tapControl(close) { !close.exists }
        }
        guard Self.systemTurnsTheWindow else { return }

        // While the iPad is on its side the buttons reach higher than the tabs:
        // the end of a list longer than the window.
        let (address, session) = try receiverOfAnEmptyLibrary()
        let video = try longVideo()
        for number in 1...9 {
            let saved = try answer(from: address, upload("片段 \(number).mp4", address, session), body: video)
            XCTAssertTrue(saved.hasPrefix("HTTP/1.1 201"), saved)
        }
        tab("媒体库").tap()
        showRows()
        // The newest stand first.
        let menu = app.buttons["file.options.片段 1.mp4"]
        scrollToEnd(menu)
        keepScreenshot("corner-on-its-side-5-list-end")
        tapMiddle(menu)
        XCTAssertTrue(app.buttons["file.move.片段 1.mp4"].waitForExistence(timeout: 5), "The last file's menu was covered")
    }

    /// Brings a row up from the bottom of the screen, where a tap meant for it
    /// lands on the tab bar, or beside the part of it that shows.
    private func scrollClear(_ row: XCUIElement) {
        revealByScrolling(row)
        for _ in 0..<2 where row.frame.midY > page.frame.minY + page.frame.height * 0.7 {
            // A drag, as a swipe can carry the row past the top.
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
                .press(forDuration: 0.1, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
        }
    }

    /// The prompt for the name of a new folder.
    private func askForFolder() -> XCUIElement {
        app.buttons["library.import"].tap()
        XCTAssertTrue(app.buttons["folder.new"].waitForExistence(timeout: 5))
        app.buttons["folder.new"].tap()
        let prompt = app.alerts["新建文件夹"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        return prompt
    }

    private func createEmptyFolder(named name: String, in parent: String? = nil, picture: String? = nil) {
        let prompt = askForFolder()
        // iOS 26 releases differ: some drop the identifiers of an alert's text
        // field and buttons, others list each button twice, nested.
        let field = prompt.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        if let picture { keepScreenshot(picture) }
        // On iOS 17 it was light, with the app's light text and pale buttons on it.
        XCTAssertLessThan(brightness(of: prompt).median, 0.5, "The prompt is not dark.")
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

    /// The 3-second sample can play to its end while the Simulator opens the
    /// player and the test waits for idle and pauses it. Dragging the timeline
    /// to its start keeps the pause.
    private func rewindToStart() {
        let clock = app.staticTexts["player.currentTime"]
        let timeline = app.descendants(matching: .any)["player.timeline"]
        XCTAssertTrue(timeline.waitForExistence(timeout: 5))
        let start = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: timeline.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)))
        expectation(for: NSPredicate { _, _ in self.seconds(clock.label) < 1 }, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
    }

    /// Waits until the video can be stepped. The controls hide 3 seconds after
    /// the first frame and are disabled while hidden, so hidden controls count
    /// as ready too.
    private func waitForPlayer() {
        let ready = app.buttons["player.nextFrame"]
        let close = app.buttons["player.close"]
        XCTAssertTrue(ready.waitForExistence(timeout: 15))
        expectation(for: NSPredicate { _, _ in ready.isEnabled || !close.isEnabled }, evaluatedWith: nil)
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
        // The spaces beside the number do not break.
        guard let range = label.range(of: #"首帧\s[0-9.]+\s秒"#, options: .regularExpression) else { return label }
        return label[range].filter { $0.isNumber || $0 == "." }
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
        if app.horizontalSizeClass == .regular || Self.systemTurnsTheWindow {
            XCTAssertFalse(toggle.waitForExistence(timeout: 2),
                           "A wide screen (an unfolded iPhone Duo) already gives landscape video room, and an iPad's window has a button of the system for turning it.")
            return
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let fullscreen = app.descendants(matching: .any)["player.fullscreen"]
        tapControl(toggle) { fullscreen.exists }
        let video = app.descendants(matching: .any)["player.video"]
        expectation(for: NSPredicate { _, _ in
            let frame = self.app.frame
            return frame.width > frame.height && video.frame.height > frame.height * 0.7
        }, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
        tapControl(app.buttons["player.fullscreenToggle"]) { !fullscreen.exists }
        expectation(for: NSPredicate { _, _ in self.app.frame.height > self.app.frame.width }, evaluatedWith: nil)
        waitForExpectations(timeout: 10)
        XCTAssertFalse(app.descendants(matching: .any)["player.fullscreen"].exists)
    }

    /// The seconds in a time as VoiceOver reads it, "1.933秒钟". No sample is a
    /// minute long. Other languages write a comma, Arabic its own digits.
    private func seconds(_ spoken: String) -> Double {
        let number = spoken.prefix { $0.isNumber || ".,٫".contains($0) }
        return Double(number.map { $0.wholeNumberValue.map(String.init) ?? "." }.joined()) ?? 0
    }
}

/// Takes one picture of the screen after the other, on a thread of its own.
private final class Camera: NSObject {
    private let pause: TimeInterval
    private let lock = NSLock()
    private var running = true
    private var pictures: [XCUIScreenshot] = []

    init(pause: TimeInterval) { self.pause = pause }

    func start() {
        Thread(target: self, selector: #selector(work), object: nil).start()
    }

    func stop() -> [XCUIScreenshot] {
        lock.lock()
        defer { lock.unlock() }
        running = false
        return pictures
    }

    @objc private func work() {
        var goesOn = true
        while goesOn {
            let picture = XCUIScreen.main.screenshot()
            lock.lock()
            pictures.append(picture)
            goesOn = running
            lock.unlock()
            Thread.sleep(forTimeInterval: pause)
        }
    }
}
