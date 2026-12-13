import XCTest

@MainActor
final class ArtboardPrototypeUITests: XCTestCase {
  private var app: XCUIApplication!

  func testScreensOnThePrototypeData() throws {
    let env = ProcessInfo.processInfo.environment
    guard let origin = env["E2E_ORIGIN"], let token = env["E2E_TOKEN"], let id = env["E2E_PROTOTYPE"] else {
      throw XCTSkip("needs E2E_ORIGIN, E2E_TOKEN and E2E_PROTOTYPE from ios/scripts/seed-prototype.ts published to a local Worker")
    }
    continueAfterFailure = false
    app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
    app.launchEnvironment = ["ARTIDECK_ORIGIN": origin, "ARTIDECK_TOKEN": token]
    app.launch()
    app.open(try XCTUnwrap(URL(string: "artideck://a/\(id)")))

    let pager = app.collectionViews["artboard.pager"]
    XCTAssertTrue(pager.waitForExistence(timeout: 30))
    let title = app.staticTexts["artboard.bar.title"]
    let action = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'artboard.bar.action.'")).firstMatch
    waitFor(title, label: "赞助区布局", timeout: 30)
    pager.swipeLeft()
    waitHittable(page("layout-b"))
    sleep(3)
    shot("pager")

    app.buttons["artboard.bar.tweaks"].tap()
    let teal = app.tables["artboard.tweaks"].buttons["青绿"]
    XCTAssertTrue(teal.waitForExistence(timeout: 10))
    teal.tap()
    sleep(2)
    shot("tweaks")
    app.buttons["artboard.tweaks.close"].tap()

    app.buttons["artboard.bar.comments"].tap()
    let markItem = app.buttons["artboard.mark.action"]
    XCTAssertTrue(markItem.waitForExistence(timeout: 5))
    markItem.tap()
    let overlay = app.otherElements["artboard.mark.overlay"]
    XCTAssertTrue(overlay.waitForExistence(timeout: 5))
    overlay.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.62))
      .press(forDuration: 0.1, thenDragTo: overlay.coordinate(withNormalizedOffset: CGVector(dx: 0.36, dy: 0.86)))
    XCTAssertTrue(app.textViews["artboard.mark.field"].waitForExistence(timeout: 10))
    sleep(1)
    app.typeText("金牌卡片的金额字太淡了")
    sleep(1)
    shot("marking")
    app.buttons["artboard.mark.send"].tap()
    let pin = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'artboard.pin.'")).firstMatch
    XCTAssertTrue(pin.waitForExistence(timeout: 20))
    sleep(1)
    shot("pinned")

    waitFor(action, state: "choose")
    action.tap()
    waitFor(title, label: "赞助卡片样式", timeout: 20)
    pager.swipeRight()
    pager.swipeRight()
    waitHittable(page("layout-b"))
    app.buttons["artboard.bar.overview"].tap()
    XCTAssertTrue(app.scrollViews["artboard.overview"].waitForExistence(timeout: 10))
    sleep(4)
    shot("overview")
    app.navigationBars.buttons.element(boundBy: 0).tap()

    waitHittable(page("layout-b"))
    pager.swipeLeft()
    pager.swipeLeft()
    waitFor(title, label: "赞助卡片样式", timeout: 20)
    action.tap()
    waitFor(title, label: "定价展示", timeout: 20)
    action.tap()
    waitFor(action, state: "submit", timeout: 20)
    action.tap()
    waitFor(action, state: "submitted", timeout: 20)
    sleep(1)
    shot("submitted")

    app.buttons["artboard.bar.questions"].tap()
    let list = app.tables["artboard.questions"]
    XCTAssertTrue(list.waitForExistence(timeout: 10))
    list.staticTexts["赞助区实现"].tap()
    waitFor(title, label: "赞助区实现", timeout: 20)
    waitFor(action, state: "pending")
    action.tap()
    waitFor(action, state: "passed", timeout: 20)
    sleep(1)
    shot("passed")
    app.buttons["artboard.bar.reject"].tap()
    let reason = app.textFields["artboard.reject.reason"]
    XCTAssertTrue(reason.waitForExistence(timeout: 5))
    reason.typeText("卡片间距比设计稿大")
    app.alerts.buttons.element(boundBy: 1).tap()
    waitFor(action, state: "rejected", timeout: 20)
    sleep(1)
    shot("rejected")

    XCUIDevice.shared.orientation = .landscapeLeft
    addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
    sleep(3)
    shot("rotated")
  }

  func testAnInteractiveBoardTakesTapsOnlyWhilePlaying() throws {
    let env = ProcessInfo.processInfo.environment
    guard let origin = env["E2E_ORIGIN"], let token = env["E2E_TOKEN"], let id = env["E2E_PROTOTYPE"] else {
      throw XCTSkip("needs E2E_ORIGIN, E2E_TOKEN and E2E_PROTOTYPE from ios/scripts/seed-prototype.ts published to a local Worker")
    }
    continueAfterFailure = false
    app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
    app.launchEnvironment = ["ARTIDECK_ORIGIN": origin, "ARTIDECK_TOKEN": token]
    app.launch()
    app.open(try XCTUnwrap(URL(string: "artideck://a/\(id)")))

    XCTAssertTrue(app.collectionViews["artboard.pager"].waitForExistence(timeout: 30))
    let title = app.staticTexts["artboard.bar.title"]
    waitFor(title, label: "赞助区布局", timeout: 30)
    app.buttons["artboard.bar.questions"].tap()
    let list = app.tables["artboard.questions"]
    XCTAssertTrue(list.waitForExistence(timeout: 10))
    list.staticTexts["定价展示"].tap()
    waitFor(title, label: "定价展示", timeout: 20)
    waitHittable(page("pricing-a"))

    let monthly = app.webViews.buttons["按月"]
    let yearly = app.webViews.buttons["按年"]
    XCTAssertTrue(monthly.waitForExistence(timeout: 30))
    sleep(4)
    tap(monthly)
    sleep(1)
    XCTAssertFalse(yearly.exists, "a board that is not playing ignores taps")

    let play = app.buttons["artboard.play.pricing-a"]
    XCTAssertTrue(play.waitForExistence(timeout: 5))
    XCTAssertFalse(play.isSelected)
    play.tap()
    XCTAssertTrue(play.isSelected)
    tap(monthly)
    XCTAssertTrue(yearly.waitForExistence(timeout: 5), "a playing board takes taps")
    shot("playing")

    play.tap()
    XCTAssertFalse(play.isSelected)
    tap(yearly)
    sleep(1)
    XCTAssertTrue(yearly.exists, "a stopped board ignores taps again")
  }

  private func tap(_ element: XCUIElement) {
    element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
  }

  private func page(_ board: String) -> XCUIElement {
    app.descendants(matching: .any)["artboard.page.\(board)"]
  }

  private func waitHittable(_ element: XCUIElement, timeout: TimeInterval = 15) {
    let found = expectation(for: NSPredicate(format: "exists == true AND hittable == true"), evaluatedWith: element)
    wait(for: [found], timeout: timeout)
  }

  private func waitFor(_ element: XCUIElement, label: String, timeout: TimeInterval = 10) {
    let found = expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: element)
    wait(for: [found], timeout: timeout)
  }

  private func waitFor(_ element: XCUIElement, state value: String, timeout: TimeInterval = 10) {
    let found = expectation(for: NSPredicate(format: "identifier == %@", "artboard.bar.action.\(value)"), evaluatedWith: element)
    wait(for: [found], timeout: timeout)
  }

  private func shot(_ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
