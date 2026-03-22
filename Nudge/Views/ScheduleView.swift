import SwiftUI

struct ScheduleView: View {
    @State private var items: [NudgeItem] = []
    @State private var isLoading = true
    private let calendarService = CalendarService()

    var body: some View {
        NavigationStack {
            ZStack {
                Sky.backgroundGradient
                    .ignoresSafeArea()

                Group {
                    if isLoading {
                        ProgressView()
                            .tint(Sky.accent)
                    } else if items.isEmpty {
                        emptyState
                    } else {
                        timelineList
                    }
                }
            }
            .navigationTitle("日程")
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await loadTimeline() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .foregroundColor(Sky.textSecondary)
                    }
                }
            }
            .task {
                await loadTimeline()
            }
            .onAppear {
                Task { await loadTimeline() }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "cloud.sun")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(Sky.morning)
                .breathing(intensity: 0.05, duration: 3.0)
            Text("接下来 7 天是晴空")
                .font(.body)
                .foregroundColor(Sky.textSecondary)
            Text("去「说一句」添加新日程")
                .font(.caption)
                .foregroundColor(Sky.textSecondary.opacity(0.7))
        }
    }

    private var timelineList: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(groupedByDay, id: \.key) { day, dayItems in
                    Section {
                        ForEach(dayItems) { item in
                            NudgeItemRow(item: item)
                                .swipeActions(edge: .trailing) {
                                    if item.type == .todo {
                                        Button {
                                            completeItem(item)
                                        } label: {
                                            Label("完成", systemImage: "checkmark")
                                        }
                                        .tint(Sky.success)
                                    }
                                }
                        }
                    } header: {
                        HStack {
                            Text(day)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundColor(Sky.text)
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                    }
                }
            }
            .padding(.bottom, 20)
        }
    }

    private var groupedByDay: [(key: String, value: [NudgeItem])] {
        var groups: [String: [NudgeItem]] = [:]
        var order: [String] = []

        for item in items {
            let dateKey: String
            if let date = item.startDate {
                dateKey = DateHelper.sectionTitle(for: date)
            } else {
                dateKey = "待安排"
            }
            if groups[dateKey] == nil {
                order.append(dateKey)
            }
            groups[dateKey, default: []].append(item)
        }

        return order.compactMap { key in
            guard let items = groups[key] else { return nil }
            return (key: key, value: items)
        }
    }

    private func loadTimeline() async {
        isLoading = true
        items = await calendarService.fetchTimeline(days: 7)
        isLoading = false
    }

    private func completeItem(_ item: NudgeItem) {
        try? calendarService.completeReminder(identifier: item.id)
        Task { await loadTimeline() }
    }
}

struct NudgeItemRow: View {
    let item: NudgeItem

    var body: some View {
        HStack(spacing: 14) {
            // Type indicator — soft pill
            RoundedRectangle(cornerRadius: 3)
                .fill(item.type == .event ?
                      Sky.accent.opacity(0.6) :
                      Sky.todo.opacity(0.6))
                .frame(width: 4, height: 36)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.body)
                    .fontWeight(.medium)
                    .strikethrough(item.isCompleted)
                    .foregroundColor(item.isCompleted ? Sky.textSecondary : Sky.text)

                HStack(spacing: 12) {
                    if let date = item.startDate {
                        if item.isAllDay {
                            Text("全天")
                                .font(.caption)
                                .foregroundColor(Sky.textSecondary)
                        } else {
                            Text(timeString(from: date))
                                .font(.caption)
                                .foregroundColor(Sky.textSecondary)
                        }
                    }

                    if let location = item.location, !location.isEmpty {
                        HStack(spacing: 2) {
                            Image(systemName: "location")
                                .font(.system(size: 9))
                            Text(location)
                        }
                        .font(.caption)
                        .foregroundColor(Sky.textSecondary)
                    }
                }
            }

            Spacer()

            if let date = item.startDate,
               let relative = DateHelper.relativeDescription(date) {
                Text(relative)
                    .font(.caption2)
                    .foregroundColor(relative == "已过期" ? .red.opacity(0.7) : Sky.success)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        (relative == "已过期" ? Color.red : Sky.success).opacity(0.08),
                        in: Capsule()
                    )
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }

    private func timeString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
