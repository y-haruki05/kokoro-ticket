import XCTest

/// インストール済みのDebugアプリを、認証用InMemory Repositoryで操作するUI回帰テスト。
final class AuthenticationKeyboardUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testLoginKeyboardAndBackgroundDismissal() {
        let app = launch()
        app.buttons["アカウントをお持ちの方"].tap()
        verifyLogin(app, prefix: "login", restoresInitialPosition: true)
    }

    func testRegistrationKeyboardAndConfirmation() {
        let app = launch()
        app.buttons["はじめての方"].tap()
        verifyRegistration(app, prefix: "register")
    }

    func testConfirmationLoginKeyboard() {
        let app = launch(arguments: ["-auth-confirmation"])
        let check = app.buttons["認証が完了したか確認する"]
        scrollTo(check, in: app)
        check.tap()
        XCTAssertTrue(app.textFields["メールアドレス"].waitForExistence(timeout: 5))
        verifyLogin(app, prefix: "confirmation-login", restoresInitialPosition: true)
    }

    func testLargeTextLoginKeyboard() {
        let app = launch(arguments: ["-auth-login"], largeText: true)
        verifyLogin(app, prefix: "large-login", restoresInitialPosition: false)
    }

    func testLargeTextRegistrationKeyboard() {
        let app = launch(arguments: ["-auth-register"], largeText: true)
        verifyRegistration(app, prefix: "large-register")
    }

    private func launch(arguments: [String] = [], largeText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "com.haruki.kokoro-ticket")
        app.launchArguments = ["-auth-preview"] + arguments
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        XCTAssertTrue(app.scrollViews.firstMatch.waitForExistence(timeout: 10))
        if arguments.isEmpty {
            XCTAssertTrue(app.buttons["はじめての方"].waitForExistence(timeout: 10))
        }
        return app
    }

    private func verifyLogin(_ app: XCUIApplication, prefix: String, restoresInitialPosition: Bool) {
        let title = app.staticTexts["おかえりなさい"]
        let email = app.textFields["メールアドレス"]
        let password = app.secureTextFields["パスワード"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        let originalTitleY = title.frame.minY
        let originalPasswordBottom = password.frame.maxY
        capture(prefix + "-before")
        email.tap()
        waitForVisibleKeyboard(app)
        assertVisible(email, aboveKeyboardIn: app)
        XCTAssertFalse(app.buttons["閉じる"].exists)
        capture(prefix + "-email-keyboard")
        if restoresInitialPosition {
            // この欄は最初からキーボードより上にある。画面を押し上げる必要はない。
            XCTAssertEqual(title.frame.minY, originalTitleY, accuracy: 2)
        }
        if email.value as? String != "kokoro@example.com" {
            email.typeText("keyboard@example.com")
        }
        password.tap()
        waitForVisibleKeyboard(app)
        assertVisible(password, aboveKeyboardIn: app)
        capture(prefix + "-password-keyboard")
        let movement = originalTitleY - title.frame.minY
        print("LAYOUT \(prefix): beforeTitleY=\(originalTitleY), keyboardTitleY=\(title.frame.minY), movement=\(movement), password=\(password.frame), keyboard=\(app.keyboards.firstMatch.frame)")
        if restoresInitialPosition {
            // パスワードマネージャーの標準アクセサリ分と入力欄の余白を許容する。
            let neededMovement = max(0, originalPasswordBottom - app.keyboards.firstMatch.frame.minY) + 60
            XCTAssertLessThanOrEqual(movement, neededMovement)
        }
        password.typeText("123456")
        dismissByBackgroundTap(app)
        capture(prefix + "-after")
        if restoresInitialPosition {
            let restored = NSPredicate { _, _ in abs(title.frame.minY - originalTitleY) <= 2 }
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: restored, object: nil)], timeout: 5), .completed)
        }
        scrollTo(app.buttons["ログイン"], in: app)
        XCTAssertTrue(app.buttons["ログイン"].isHittable)
        XCTAssertTrue(app.buttons["ログイン"].isEnabled)
    }

    private func verifyRegistration(_ app: XCUIApplication, prefix: String) {
        let email = app.textFields["メールアドレス"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        capture(prefix + "-before")
        email.tap()
        waitForVisibleKeyboard(app)
        assertVisible(email, aboveKeyboardIn: app)
        XCTAssertFalse(app.buttons["閉じる"].exists)
        capture(prefix + "-email-keyboard")
        email.typeText("keyboard@example.com")
        for label in ["パスワード", "パスワード確認"] {
            let field = app.secureTextFields[label]
            field.tap()
            waitForVisibleKeyboard(app)
            assertVisible(field, aboveKeyboardIn: app)
            field.typeText("123456")
            capture(prefix + "-" + label + "-keyboard")
        }
        dismissByBackgroundTap(app)
        capture(prefix + "-after")
        let submit = app.buttons["新規登録"]
        scrollTo(submit, in: app)
        XCTAssertTrue(submit.isHittable)
        XCTAssertTrue(submit.isEnabled)
        submit.tap()
        XCTAssertTrue(app.staticTexts["確認メールを送信しました"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        capture(prefix + "-confirmation")
        let changeEmail = app.buttons["メールアドレスを変更する"]
        scrollTo(changeEmail, in: app)
        XCTAssertTrue(changeEmail.isHittable)
        changeEmail.tap()
        XCTAssertTrue(app.textFields["メールアドレス"].waitForExistence(timeout: 5))
    }

    private func waitForVisibleKeyboard(_ app: XCUIApplication) {
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let visible = NSPredicate { _, _ in
            keyboard.exists && keyboard.frame.minY < app.frame.height - 100
        }
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: visible, object: nil)], timeout: 5)
        print("KEYBOARD: frame=\(keyboard.frame), screen=\(app.frame), focused=\(app.debugDescription.contains("Keyboard Focused"))")
        XCTAssertEqual(result, .completed)
    }

    private func assertVisible(_ field: XCUIElement, aboveKeyboardIn app: XCUIApplication) {
        let navigationBar = app.navigationBars.firstMatch
        let visibleTop = navigationBar.exists ? navigationBar.frame.maxY : app.frame.minY
        XCTAssertGreaterThanOrEqual(field.frame.minY, visibleTop - 1)
        XCTAssertLessThanOrEqual(field.frame.maxY, app.keyboards.firstMatch.frame.minY)
        XCTAssertTrue(field.isHittable)
    }

    private func dismissByBackgroundTap(_ app: XCUIApplication) {
        // 左余白は入力欄・表示切替・ボタンと重ならない。
        app.scrollViews["authenticationFormScroll"].coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.25)).tap()
        let hidden = NSPredicate { _, _ in
            !app.keyboards.firstMatch.exists || app.keyboards.firstMatch.frame.minY >= app.frame.maxY
        }
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: hidden, object: nil)], timeout: 5)
        print("DISMISS: scroll=\(app.scrollViews["authenticationFormScroll"].frame), keyboard=\(app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame : .zero), focused=\(app.debugDescription.contains("Keyboard Focused"))")
        XCTAssertEqual(result, .completed)
        XCTAssertFalse(app.debugDescription.contains("Keyboard Focused"))
    }

    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<15 {
            if element.isHittable { return }
            let form = app.scrollViews["authenticationFormScroll"]
            (form.exists ? form : app.scrollViews.firstMatch).swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
