import XCTest
@testable import Nudge

final class LLMServiceTests: XCTestCase {

    // MARK: - Flexible JSON Parsing

    func testParseStandardEvent() {
        let json: [String: Any] = [
            "type": "event",
            "title": "和老王吃饭",
            "startDate": "2026-03-20T15:00:00+08:00",
            "endDate": "2026-03-20T16:00:00+08:00",
            "location": "国贸三期"
        ]
        let result = LLMParseResponse.from(json: json)

        XCTAssertEqual(result.type, .event)
        XCTAssertEqual(result.title, "和老王吃饭")
        XCTAssertEqual(result.location, "国贸三期")
        XCTAssertNotNil(result.startDate)
        XCTAssertNotNil(result.endDate)
    }

    func testParseTodo() {
        let json: [String: Any] = [
            "type": "todo",
            "title": "买牛奶",
            "due_date": "2026-03-19T09:00:00+08:00"
        ]
        let result = LLMParseResponse.from(json: json)

        XCTAssertEqual(result.type, .todo)
        XCTAssertEqual(result.title, "买牛奶")
        XCTAssertNotNil(result.startDate)
    }

    func testParseMinimalFields() {
        // LLM returns almost nothing — should still work
        let json: [String: Any] = [
            "type": "event",
            "title": "开会"
        ]
        let result = LLMParseResponse.from(json: json)

        XCTAssertEqual(result.title, "开会")
        XCTAssertEqual(result.reminderMinutes, 15) // default
        XCTAssertFalse(result.isAllDay)
    }

    func testParseAlternativeFieldNames() {
        // LLM uses non-standard field names
        let json: [String: Any] = [
            "kind": "task",
            "summary": "审阅合同",
            "date": "2026-03-20T10:00:00+08:00",
            "place": "办公室"
        ]
        let result = LLMParseResponse.from(json: json)

        XCTAssertEqual(result.type, .todo) // "task" → todo
        XCTAssertEqual(result.title, "审阅合同")
        XCTAssertEqual(result.location, "办公室")
        XCTAssertNotNil(result.startDate)
    }

    func testParseWithReminders() {
        let json: [String: Any] = [
            "type": "event",
            "title": "会议",
            "start": "2026-03-20T14:00:00+08:00",
            "reminders": [["minutesBefore": 30]]
        ]
        let result = LLMParseResponse.from(json: json)

        XCTAssertEqual(result.reminderMinutes, 30)
    }

    // MARK: - Markdown Stripping

    func testStripMarkdownCodeBlock() {
        let input = "```json\n{\"type\": \"event\"}\n```"
        let result = LLMService.stripMarkdownCodeBlock(input)
        XCTAssertEqual(result, "{\"type\": \"event\"}")
    }

    // MARK: - Date Helper

    func testDisplayDateToday() {
        let display = DateHelper.displayDate(Date())
        XCTAssertTrue(display.contains("今天"))
    }

    func testRelativeDescription() {
        let soon = Date().addingTimeInterval(1800)
        let desc = DateHelper.relativeDescription(soon)
        XCTAssertNotNil(desc)
        XCTAssertTrue(desc!.contains("分钟后"))
    }
}
