import Foundation
import EventKit

// MARK: - LLM Parse Result (flexible, dictionary-based)

/// Parsed from LLM's free-form JSON response. No strict schema —
/// the app extracts what it can and fills in sensible defaults.
struct LLMParseResponse {
    var type: ItemType
    var title: String
    var startDate: Date?
    var endDate: Date?
    var location: String?
    var isAllDay: Bool
    var recurrenceFrequency: String?  // "daily", "weekly", "monthly", "yearly" or nil
    var recurrenceInterval: Int
    var reminderMinutes: Int          // minutes before to remind
    var notes: String?
    var priority: String?             // "high", "medium", "low" or nil

    enum ItemType: String {
        case event
        case todo
    }

    /// Safe empty fallback (used when Binding needs a non-nil default)
    static let empty = LLMParseResponse(
        type: .event, title: "", startDate: nil, endDate: nil,
        location: nil, isAllDay: false, recurrenceFrequency: nil,
        recurrenceInterval: 1, reminderMinutes: 0, notes: nil, priority: nil
    )

    /// Parse from raw JSON dictionary — tolerates any field naming, missing fields, weird formats.
    static func from(json: [String: Any], referenceDate: Date = Date(), timeZone: TimeZone = .current) -> LLMParseResponse {
        // Type: look for common keys
        let typeStr = (json["type"] as? String ?? json["item_type"] as? String ?? json["kind"] as? String ?? "event").lowercased()
        let type: ItemType = typeStr.contains("todo") || typeStr.contains("task") || typeStr.contains("remind") ? .todo : .event

        // Title: try various field names
        let title = json["title"] as? String
            ?? json["name"] as? String
            ?? json["summary"] as? String
            ?? json["event"] as? String
            ?? json["task"] as? String
            ?? "未命名事项"

        // Dates: try to parse from various formats
        let startDate = parseDate(from: json, keys: ["startDate", "start_date", "start", "date", "time", "dueDate", "due_date", "due", "datetime", "dateTime", "date_time", "remind_at", "remindAt", "reminder_time", "reminderTime", "scheduled_time"], timeZone: timeZone)
        var endDate = parseDate(from: json, keys: ["endDate", "end_date", "end", "endTime", "end_time"], timeZone: timeZone)

        // All day (parsed early because endDate default depends on it)
        let isAllDay = json["isAllDay"] as? Bool
            ?? json["is_all_day"] as? Bool
            ?? json["allDay"] as? Bool
            ?? json["all_day"] as? Bool
            ?? false

        // If no end date but has start, default duration based on all-day or not
        if endDate == nil, let start = startDate, type == .event {
            if isAllDay {
                endDate = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: start))
            } else {
                endDate = start.addingTimeInterval(3600)
            }
        }

        // Location: try various keys
        let location = json["location"] as? String
            ?? json["place"] as? String
            ?? json["venue"] as? String
            ?? json["address"] as? String

        // Recurrence
        let recurrence = json["recurrence"] as? [String: Any] ?? json["repeat"] as? [String: Any]
        let recurrenceFrequency = recurrence?["frequency"] as? String ?? recurrence?["freq"] as? String
        let recurrenceInterval = recurrence?["interval"] as? Int ?? 1

        // Reminder: extract minutes, handle nested or flat
        var reminderMinutes = 0 // default: 到点提醒
        if let reminders = json["reminders"] as? [[String: Any]], let first = reminders.first {
            if let mins = first["minutesBefore"] as? Int ?? first["minutes_before"] as? Int ?? first["minutes"] as? Int {
                reminderMinutes = mins
            }
        } else if let mins = json["reminderMinutes"] as? Int ?? json["reminder_minutes"] as? Int ?? json["reminder"] as? Int {
            reminderMinutes = mins
        }

        // Notes
        let notes = json["notes"] as? String ?? json["note"] as? String ?? json["description"] as? String

        // Priority
        let priority = json["priority"] as? String

        return LLMParseResponse(
            type: type,
            title: title,
            startDate: startDate,
            endDate: endDate,
            location: location,
            isAllDay: isAllDay,
            recurrenceFrequency: recurrenceFrequency,
            recurrenceInterval: recurrenceInterval,
            reminderMinutes: reminderMinutes,
            notes: notes,
            priority: priority
        )
    }

    // MARK: - Flexible Date Parsing

    /// Try multiple keys and multiple date formats.
    private static func parseDate(from json: [String: Any], keys: [String], timeZone: TimeZone) -> Date? {
        for key in keys {
            if let value = json[key] {
                if let date = flexibleDateParse(value, timeZone: timeZone) {
                    return date
                }
            }
        }
        return nil
    }

    /// Parse a date from various representations: ISO 8601, common formats, timestamps.
    private static func flexibleDateParse(_ value: Any, timeZone: TimeZone) -> Date? {
        // Already a number (timestamp)?
        if let timestamp = value as? TimeInterval {
            return Date(timeIntervalSince1970: timestamp)
        }

        guard let str = value as? String, !str.isEmpty else { return nil }

        // ISO 8601 variants
        let iso1 = ISO8601DateFormatter()
        iso1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso1.date(from: str) { return d }

        let iso2 = ISO8601DateFormatter()
        iso2.formatOptions = [.withInternetDateTime]
        if let d = iso2.date(from: str) { return d }

        let iso3 = ISO8601DateFormatter()
        iso3.formatOptions = [.withFullDate]
        if let d = iso3.date(from: str) { return d }

        // Common date/time formats (en_US_POSIX locale)
        let enFormats = [
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",   // +08:00 style
            "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd",
            "yyyy/MM/dd HH:mm:ss",
            "yyyy/MM/dd HH:mm",
            "yyyy/MM/dd",
            "MM/dd/yyyy HH:mm",
            "MM-dd HH:mm",
        ]
        let df = DateFormatter()
        df.timeZone = timeZone
        df.locale = Locale(identifier: "en_US_POSIX")
        for fmt in enFormats {
            df.dateFormat = fmt
            if let d = df.date(from: str) { return d }
        }

        // Chinese date formats (zh_CN locale)
        let cnFormats = [
            "yyyy年M月d日 HH:mm",
            "yyyy年M月d日HH:mm",
            "yyyy年M月d日 H:mm",
            "yyyy年M月d日 HH:mm:ss",
            "yyyy年M月d日",
            "M月d日 HH:mm",
            "M月d日HH:mm",
            "M月d日",
        ]
        let cnDf = DateFormatter()
        cnDf.timeZone = timeZone
        cnDf.locale = Locale(identifier: "zh_CN")
        for fmt in cnFormats {
            cnDf.dateFormat = fmt
            if let d = cnDf.date(from: str) { return d }
        }

        return nil
    }
}

// MARK: - App Internal Model

struct NudgeItem: Identifiable {
    let id: String
    let title: String
    let type: ItemType
    let startDate: Date?
    let endDate: Date?
    let location: String?
    let isAllDay: Bool
    let isCompleted: Bool
    let notes: String?
    let calendarColor: String?

    enum ItemType {
        case event
        case todo
    }

    static func from(event: EKEvent) -> NudgeItem {
        NudgeItem(
            id: event.eventIdentifier ?? UUID().uuidString,
            title: event.title ?? "Untitled",
            type: .event,
            startDate: event.startDate,
            endDate: event.endDate,
            location: event.location,
            isAllDay: event.isAllDay,
            isCompleted: false,
            notes: event.notes,
            calendarColor: nil
        )
    }

    static func from(reminder: EKReminder) -> NudgeItem {
        let dueDate: Date? = reminder.dueDateComponents?.date
        // Only all-day if no hour/minute was set
        let hasTime = reminder.dueDateComponents?.hour != nil
        return NudgeItem(
            id: reminder.calendarItemIdentifier,
            title: reminder.title ?? "Untitled",
            type: .todo,
            startDate: dueDate,
            endDate: nil,
            location: nil,
            isAllDay: !hasTime,
            isCompleted: reminder.isCompleted,
            notes: reminder.notes,
            calendarColor: nil
        )
    }
}

// MARK: - LLM Prompt

enum LLMPrompt {
    static func system() -> String {
        """
        你是一个日程助手。用户会用自然语言告诉你要安排的事情，你把它解析成 JSON。

        规则：
        1. 只返回 JSON，不要解释。
        2. 用用户给的当前时间来推算相对日期（明天、下周三、月底等）。
        3. 必须使用以下字段名：type, title, startDate, endDate, location, isAllDay, reminderMinutes, notes, priority。
        4. 日期必须用 ISO 8601 格式带时区，例如 "2026-03-20T10:30:00+08:00"。
        5. 如果用户没说具体时间但明显是个日程，给一个合理的默认时间。
        6. 区分 event（日历事件，有明确的开始和结束时间段）和 todo（待办事项/提醒）。
        7. 无论是 event 还是 todo，只要用户提到了具体时间，都必须设置 startDate。"提醒我明天10点做XX" = todo + startDate。
        8. 用户说"提前X分钟提醒"，设置 reminderMinutes 为对应的数字。没说则默认 0。
        9. 用户说什么语言你就用什么语言写标题。
        """
    }

    static func user(input: String, now: Date, timeZone: TimeZone) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        let nowString = formatter.string(from: now)

        let weekdayFormatter = DateFormatter()
        weekdayFormatter.locale = Locale(identifier: "zh_CN")
        weekdayFormatter.dateFormat = "yyyy年M月d日 EEEE"
        let dateDesc = weekdayFormatter.string(from: now)

        return """
        当前时间：\(nowString)
        今天是：\(dateDesc)
        时区：\(timeZone.identifier)

        用户说：\(input)
        """
    }
}
