import Foundation

enum DateHelper {
    /// Format date for display in Chinese style
    static func displayDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")

        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            formatter.dateFormat = "今天 HH:mm"
        } else if calendar.isDateInTomorrow(date) {
            formatter.dateFormat = "明天 HH:mm"
        } else if isWithinWeek(date) {
            formatter.dateFormat = "EEEE HH:mm"
        } else if calendar.component(.year, from: date) == calendar.component(.year, from: Date()) {
            formatter.dateFormat = "M月d日 HH:mm"
        } else {
            formatter.dateFormat = "yyyy年M月d日 HH:mm"
        }

        return formatter.string(from: date)
    }

    /// Format for all-day events
    static func displayDateOnly(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")

        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "今天"
        } else if calendar.isDateInTomorrow(date) {
            return "明天"
        } else if isWithinWeek(date) {
            formatter.dateFormat = "EEEE"
        } else {
            formatter.dateFormat = "M月d日"
        }

        return formatter.string(from: date)
    }

    /// Relative description like "2小时后" or "已过期"
    static func relativeDescription(_ date: Date) -> String? {
        let now = Date()
        let interval = date.timeIntervalSince(now)

        if interval < 0 {
            return "已过期"
        } else if interval < 60 {
            return "即将开始"
        } else if interval < 3600 {
            let minutes = Int(interval / 60)
            return "\(minutes)分钟后"
        } else if interval < 86400 {
            let hours = Int(interval / 3600)
            return "\(hours)小时后"
        }
        return nil
    }

    /// Section header for grouping items
    static func sectionTitle(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "今天"
        } else if calendar.isDateInTomorrow(date) {
            return "明天"
        } else {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_CN")
            formatter.dateFormat = "M月d日 EEEE"
            return formatter.string(from: date)
        }
    }

    private static func isWithinWeek(_ date: Date) -> Bool {
        let calendar = Calendar.current
        let now = Date()
        guard let weekLater = calendar.date(byAdding: .day, value: 7, to: now) else {
            return false
        }
        return date >= now && date <= weekLater
    }
}
