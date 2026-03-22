import Foundation
import EventKit

/// Manages all interactions with Apple Calendar (EKEvent) and Reminders (EKReminder).
class CalendarService {
    let eventStore = EKEventStore()

    private static let selectedCalendarKey = "selectedEventCalendarIdentifier"
    private static let selectedReminderCalendarKey = "selectedReminderCalendarIdentifier"

    // MARK: - Calendar Selection

    /// All writable event calendars (includes synced calendars like Feishu, Google, etc.)
    func writableEventCalendars() -> [EKCalendar] {
        eventStore.calendars(for: .event)
            .filter { $0.allowsContentModifications }
            .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    /// All writable reminder calendars
    func writableReminderCalendars() -> [EKCalendar] {
        eventStore.calendars(for: .reminder)
            .filter { $0.allowsContentModifications }
            .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    /// The selected event calendar, falling back to system default
    func selectedEventCalendar() -> EKCalendar? {
        if let id = UserDefaults.standard.string(forKey: Self.selectedCalendarKey),
           let cal = eventStore.calendar(withIdentifier: id),
           cal.allowsContentModifications {
            return cal
        }
        return eventStore.defaultCalendarForNewEvents
    }

    /// The selected reminder calendar, falling back to system default
    func selectedReminderCalendar() -> EKCalendar? {
        if let id = UserDefaults.standard.string(forKey: Self.selectedReminderCalendarKey),
           let cal = eventStore.calendar(withIdentifier: id),
           cal.allowsContentModifications {
            return cal
        }
        return eventStore.defaultCalendarForNewReminders()
    }

    static func saveSelectedEventCalendar(_ identifier: String) {
        UserDefaults.standard.set(identifier, forKey: selectedCalendarKey)
    }

    static func saveSelectedReminderCalendar(_ identifier: String) {
        UserDefaults.standard.set(identifier, forKey: selectedReminderCalendarKey)
    }

    // MARK: - Permissions

    func requestCalendarAccess() async throws -> Bool {
        if #available(iOS 17.0, *) {
            return try await eventStore.requestFullAccessToEvents()
        } else {
            return try await eventStore.requestAccess(to: .event)
        }
    }

    func requestRemindersAccess() async throws -> Bool {
        if #available(iOS 17.0, *) {
            return try await eventStore.requestFullAccessToReminders()
        } else {
            return try await eventStore.requestAccess(to: .reminder)
        }
    }

    // MARK: - Create from LLMParseResponse

    func create(from parsed: LLMParseResponse) throws -> String {
        switch parsed.type {
        case .event:
            return try createEvent(from: parsed)
        case .todo:
            return try createReminder(from: parsed)
        }
    }

    private func createEvent(from parsed: LLMParseResponse) throws -> String {
        let event = EKEvent(eventStore: eventStore)
        event.title = parsed.title
        event.location = parsed.location
        event.notes = parsed.notes
        event.isAllDay = parsed.isAllDay

        guard let calendar = selectedEventCalendar() else {
            throw CalendarError.noCalendar("没有可用的日历账户，请在系统设置中添加日历账户")
        }
        event.calendar = calendar

        guard let start = parsed.startDate else {
            throw CalendarError.missingDate("日程事件需要一个开始时间")
        }
        event.startDate = start
        event.endDate = parsed.endDate ?? start.addingTimeInterval(3600)

        // Reminder alarm
        let alarm = EKAlarm(relativeOffset: TimeInterval(-parsed.reminderMinutes * 60))
        event.addAlarm(alarm)

        // Recurrence
        if let freq = parsed.recurrenceFrequency {
            let ekFreq: EKRecurrenceFrequency
            switch freq.lowercased() {
            case "daily": ekFreq = .daily
            case "weekly": ekFreq = .weekly
            case "monthly": ekFreq = .monthly
            case "yearly": ekFreq = .yearly
            default: ekFreq = .weekly
            }
            let rule = EKRecurrenceRule(recurrenceWith: ekFreq, interval: parsed.recurrenceInterval, end: nil)
            event.addRecurrenceRule(rule)
        }

        try eventStore.save(event, span: .thisEvent)
        return event.eventIdentifier ?? ""
    }

    private func createReminder(from parsed: LLMParseResponse) throws -> String {
        let reminder = EKReminder(eventStore: eventStore)
        reminder.title = parsed.title
        reminder.notes = parsed.notes

        guard let calendar = selectedReminderCalendar() else {
            throw CalendarError.noCalendar("没有可用的提醒事项列表，请在系统设置中添加")
        }
        reminder.calendar = calendar

        if let priority = parsed.priority?.lowercased() {
            switch priority {
            case "high": reminder.priority = 1
            case "medium": reminder.priority = 5
            case "low": reminder.priority = 9
            default: break
            }
        }

        if let dueDate = parsed.startDate {
            reminder.dueDateComponents = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: dueDate
            )
            let alarm = EKAlarm(relativeOffset: TimeInterval(-parsed.reminderMinutes * 60))
            reminder.addAlarm(alarm)
        }

        try eventStore.save(reminder, commit: true)
        return reminder.calendarItemIdentifier
    }

    // MARK: - Fetch Events

    func fetchEvents(from startDate: Date, to endDate: Date) -> [EKEvent] {
        let predicate = eventStore.predicateForEvents(withStart: startDate, end: endDate, calendars: nil)
        return eventStore.events(matching: predicate)
    }

    // MARK: - Fetch Reminders

    func fetchReminders(includeCompleted: Bool = false) async -> [EKReminder] {
        let predicate = eventStore.predicateForReminders(in: nil)
        return await withCheckedContinuation { continuation in
            eventStore.fetchReminders(matching: predicate) { reminders in
                let results = (reminders ?? []).filter { includeCompleted || !$0.isCompleted }
                continuation.resume(returning: results)
            }
        }
    }

    // MARK: - Fetch Unified Timeline

    /// Schedule tab: only calendar events, no reminders
    func fetchTimeline(days: Int = 7) async -> [NudgeItem] {
        let now = Date()
        let startOfToday = Calendar.current.startOfDay(for: now)
        let endDate = Calendar.current.date(byAdding: .day, value: days, to: startOfToday)!

        let events = fetchEvents(from: startOfToday, to: endDate).map { NudgeItem.from(event: $0) }

        return events.sorted { a, b in
            guard let dateA = a.startDate else { return false }
            guard let dateB = b.startDate else { return true }
            return dateA < dateB
        }
    }

    // MARK: - Delete / Complete

    func deleteEvent(identifier: String) throws {
        guard let event = eventStore.event(withIdentifier: identifier) else {
            throw CalendarError.notFound
        }
        try eventStore.remove(event, span: .thisEvent)
    }

    func completeReminder(identifier: String) throws {
        guard let item = eventStore.calendarItem(withIdentifier: identifier) as? EKReminder else {
            throw CalendarError.notFound
        }
        item.isCompleted = true
        try eventStore.save(item, commit: true)
    }

    // MARK: - Errors

    enum CalendarError: LocalizedError {
        case missingDate(String)
        case noCalendar(String)
        case notFound

        var errorDescription: String? {
            switch self {
            case .missingDate(let msg): return msg
            case .noCalendar(let msg): return msg
            case .notFound: return "找不到该项目"
            }
        }
    }
}
