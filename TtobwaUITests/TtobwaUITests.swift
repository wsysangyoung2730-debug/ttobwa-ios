import XCTest

@MainActor
final class TtobwaUITests: XCTestCase {
    func testRegisterWriteMemoBackdateMemoryAndFindItInSearch() throws {
        let app = try launchIsolatedApp()
        register(in: app, name: "Mina", from: "uitest.ready")
        tap(row(in: app, containing: "Mina"))

        tap(app.segmentedControls.buttons["메모"])
        tap(app.buttons["detail.add"])
        let memo = app.descendants(matching: .any).matching(identifier: "memo.text").firstMatch
        tap(memo)
        XCTAssertFalse(app.buttons["memo.save"].isEnabled)
        memo.typeText("Violin")
        tap(app.buttons["memo.save"])
        XCTAssertTrue(row(in: app, containing: "Violin").waitForExistence(timeout: 5))

        tap(app.segmentedControls.buttons["타임라인"])
        addMemory(in: app, title: "Seoul")
        let yesterday = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: .now))
        addMemory(in: app, title: "Busan", date: yesterday)

        // 나중에 입력한 과거 기록이 오늘의 추억보다 아래에 있어야 한다.
        let older = row(in: app, containing: "Busan")
        let newer = row(in: app, containing: "Seoul")
        XCTAssertTrue(newer.waitForExistence(timeout: 5))
        XCTAssertLessThan(newer.frame.minY, older.frame.minY)
        let expected = yesterday.formatted(.dateTime.month().day().locale(Locale(identifier: "ko_KR")))
        XCTAssertTrue(older.label.contains(expected), older.label)

        let back = app.navigationBars.buttons.matching(
            NSPredicate(format: "identifier != 'detail.add' AND identifier != 'person.edit'")
        ).firstMatch
        tap(back)
        XCTAssertTrue(app.buttons["people.add"].waitForExistence(timeout: 5))
        tap(app.tabBars.buttons["검색"])
        let search = app.searchFields.firstMatch
        tap(search)
        search.typeText("Busan")
        let hit = row(in: app, containing: "Busan")
        XCTAssertTrue(hit.waitForExistence(timeout: 5))
        XCTAssertTrue(hit.label.contains("Mina"))
        XCTAssertFalse(row(in: app, containing: "Seoul").exists)
        tap(hit)
        XCTAssertTrue(app.navigationBars["추억"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Busan"].exists)
    }

    func testRelationshipFilterOrderAndPeopleSearch() throws {
        let app = try launchIsolatedApp()
        register(in: app, name: "Ayla", from: "uitest.ready")
        register(in: app, name: "Yuna", from: "people.add", relation: "친구")
        let ayla = row(in: app, containing: "Ayla")
        let yuna = row(in: app, containing: "Yuna")

        chooseOrder(in: app, title: "이름순")
        XCTAssertLessThan(ayla.frame.minY, yuna.frame.minY)
        chooseOrder(in: app, title: "최근 등록순")
        XCTAssertLessThan(yuna.frame.minY, ayla.frame.minY)

        tap(app.segmentedControls.buttons["친구"])
        waitUntilGone(ayla)
        XCTAssertTrue(yuna.exists)
        tap(app.segmentedControls.buttons["전체"])
        XCTAssertTrue(ayla.waitForExistence(timeout: 5))

        let search = app.searchFields.firstMatch
        tap(search)
        search.typeText("Ayl")
        waitUntilGone(yuna)
        XCTAssertTrue(ayla.exists)
        search.typeText("x")
        waitUntilGone(ayla)
        let empty = NSPredicate(format: "label CONTAINS %@", "검색 결과가 없어요")
        XCTAssertTrue(app.descendants(matching: .any).matching(empty).firstMatch.waitForExistence(timeout: 5))
    }

    func testCreateCircleAndFilterPeople() throws {
        let app = try launchIsolatedApp()
        register(in: app, name: "Iris", from: "uitest.ready")
        tap(app.buttons["people.add"])
        let field = app.textFields["person.name"]
        tap(field)
        field.typeText("Sonny")
        tap(app.descendants(matching: .any).matching(identifier: "person.circles").firstMatch)
        let input = app.textFields["circles.input"]
        tap(input)
        input.typeText("Bookclub")
        tap(app.buttons["circles.create"])
        tap(app.navigationBars["모임 선택"].buttons.firstMatch)
        tap(app.buttons["person.save"])
        let member = row(in: app, containing: "Sonny")
        let other = row(in: app, containing: "Iris")
        XCTAssertTrue(member.waitForExistence(timeout: 5))
        tap(app.buttons["Bookclub"].firstMatch)
        waitUntilGone(other)
        XCTAssertTrue(member.exists)
        tap(app.buttons["모임 전체"])
        XCTAssertTrue(other.waitForExistence(timeout: 5))
    }

    func testReviewMemoAndFindOriginalOnCalendar() throws {
        let app = try launchIsolatedApp()
        register(in: app, name: "Dana", from: "uitest.ready")
        tap(row(in: app, containing: "Dana"))
        tap(app.segmentedControls.buttons["메모"])
        tap(app.buttons["detail.add"])
        let memo = app.descendants(matching: .any).matching(identifier: "memo.text").firstMatch
        tap(memo)
        memo.typeText("ENFP")
        tap(app.buttons["memo.edit.mbti"])
        let field = app.textFields["memo.correction"]
        tap(field)
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "ISTJ")
        tap(app.buttons["memo.correction.select"])
        tap(app.buttons["memo.save"])
        XCTAssertTrue(row(in: app, containing: "ENFP").waitForExistence(timeout: 5))
        tap(app.segmentedControls.buttons["프로필"])
        let updated = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'ISTJ'")).firstMatch
        XCTAssertTrue(updated.waitForExistence(timeout: 5))
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.tabBars.buttons["기록"])
        tap(app.buttons["journal.calendar"])
        let day = Calendar.current.component(.day, from: .now)
        let today = app.buttons["calendar.day.\(day)"]
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        XCTAssertTrue((today.value as? String)?.contains("메모 1건") == true)
        tap(app.buttons["calendar.previous"])
        tap(app.buttons["calendar.today"])
        XCTAssertTrue(today.isSelected)
    }

    func testCreateCompleteAndReopenFollowUp() throws {
        let app = try launchIsolatedApp()
        register(in: app, name: "Toby", from: "uitest.ready")
        tap(row(in: app, containing: "Toby"))
        tap(app.buttons["profile.followup"])
        let field = app.descendants(matching: .any).matching(identifier: "followup.title").firstMatch
        tap(field)
        XCTAssertFalse(app.buttons["followup.save"].isEnabled)
        field.typeText("Bring book")
        tap(app.buttons["followup.save"])
        let toggle = app.buttons["followup.toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.tabBars.buttons["챙길 일"])
        tap(toggle)
        waitUntilGone(toggle)
        tap(app.segmentedControls.buttons["완료 1"])
        tap(toggle)
        waitUntilGone(toggle)
        tap(app.segmentedControls.buttons["예정"])
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertTrue(toggle.label.contains("Bring book"))
    }

    func testAddSingleMemoryForTwoPeople() throws {
        let app = try launchIsolatedApp()
        register(in: app, name: "Nova", from: "uitest.ready")
        register(in: app, name: "Max", from: "people.add")
        tap(row(in: app, containing: "Nova"))
        tap(app.segmentedControls.buttons["타임라인"])
        tap(app.buttons["detail.add"])
        let field = app.textFields["memory.title"]
        tap(field)
        field.typeText("Picnic")
        tap(app.descendants(matching: .any).matching(identifier: "memory.participants").firstMatch)
        tap(row(in: app, containing: "Max"))
        tap(app.buttons["memory.participants.done"])
        tap(app.buttons["memory.save"])
        XCTAssertTrue(row(in: app, containing: "Picnic").waitForExistence(timeout: 5))
        tap(app.navigationBars.buttons.firstMatch)
        tap(row(in: app, containing: "Max"))
        tap(app.segmentedControls.buttons["타임라인"])
        XCTAssertTrue(row(in: app, containing: "Picnic").waitForExistence(timeout: 5))
    }

    private func launchIsolatedApp() throws -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uitesting", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
        // 실제 저장소에서는 입력이나 탭을 한 번도 수행하지 않는다.
        let ready = app.buttons["uitest.ready"].waitForExistence(timeout: 12)
        return try XCTUnwrap(ready ? app : nil, "빈 메모리 저장소를 확인하지 못해 테스트를 중단합니다.")
    }

    private func register(in app: XCUIApplication, name: String, from button: String, relation: String? = nil) {
        tap(app.buttons[button])
        let field = app.textFields["person.name"]
        tap(field)
        XCTAssertFalse(app.buttons["person.save"].isEnabled)
        field.typeText(name)
        if let relation {
            tap(app.segmentedControls["person.relation"].buttons[relation])
        }
        tap(app.buttons["person.save"])
        XCTAssertTrue(row(in: app, containing: name).waitForExistence(timeout: 5))
    }

    private func addMemory(in app: XCUIApplication, title: String, date: Date? = nil) {
        tap(app.buttons["detail.add"])
        let field = app.textFields["memory.title"]
        tap(field)
        XCTAssertFalse(app.buttons["memory.save"].isEnabled)
        field.typeText(title)
        if let date { selectDay(date, in: app) }
        tap(app.buttons["memory.save"])
        XCTAssertTrue(row(in: app, containing: title).waitForExistence(timeout: 5))
    }

    private func selectDay(_ day: Date, in app: XCUIApplication) {
        let picker = app.descendants(matching: .any).matching(identifier: "memory.date").firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        let dateButton = picker.buttons.firstMatch
        tap(dateButton.exists ? dateButton : picker)

        // 매월 1일에도 전날을 고를 수 있도록 월 이동을 먼저 처리한다.
        if !Calendar.current.isDate(day, equalTo: .now, toGranularity: .month) {
            let previous = NSPredicate(format: "label IN %@", ["이전 달", "이전달", "이전 월", "Previous Month"])
            tap(app.buttons.matching(previous).firstMatch)
        }

        let formats = ["ko_KR", "en_US", "en_GB"].map { locale in
            day.formatted(.dateTime.month(.wide).day().locale(Locale(identifier: locale)))
        }
        let label = NSCompoundPredicate(orPredicateWithSubpredicates: formats.map {
            NSPredicate(format: "label CONTAINS %@", $0)
        })
        let dayButton = app.buttons.matching(label).firstMatch
        let dayCell = app.cells.matching(label).firstMatch
        tap(dayButton.waitForExistence(timeout: 2) ? dayButton : dayCell)
        let dismiss = app.descendants(matching: .any).matching(identifier: "PopoverDismissRegion").firstMatch
        if dismiss.exists && dismiss.isHittable {
            dismiss.tap()
        } else if !app.buttons["memory.save"].isHittable {
            let close = NSPredicate(format: "label IN %@", ["닫기", "완료", "Close", "Done"])
            tap(app.buttons.matching(close).firstMatch)
        }
    }

    private func chooseOrder(in app: XCUIApplication, title: String) {
        tap(app.buttons["people.sort"])
        let option = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
        if !option.waitForExistence(timeout: 1), app.buttons["정렬 기준"].exists {
            tap(app.buttons["정렬 기준"])
        }
        tap(option)
        waitUntilGone(option)
    }

    private func row(in app: XCUIApplication, containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func waitUntilGone(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 5), .completed, file: file, line: line)
    }

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "화면에 없는 항목: \(element)", file: file, line: line)
        element.tap()
    }
}
