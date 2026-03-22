import SwiftUI

struct TodoView: View {
    @State private var items: [NudgeItem] = []
    @State private var isLoading = true
    @State private var showCompleted = false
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
                        todoList
                    }
                }
            }
            .navigationTitle("待办")
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Toggle("显示已完成", isOn: $showCompleted)
                        Button {
                            Task { await loadTodos() }
                        } label: {
                            Label("刷新", systemImage: "arrow.clockwise")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundColor(Sky.textSecondary)
                    }
                }
            }
            .task {
                await loadTodos()
            }
            .onAppear {
                Task { await loadTodos() }
            }
            .onChange(of: showCompleted) { _ in
                Task { await loadTodos() }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "leaf")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(Sky.success)
                .breathing(intensity: 0.05, duration: 3.0)
            Text("没有待办事项")
                .font(.body)
                .foregroundColor(Sky.textSecondary)
            Text("去「说一句」添加新待办")
                .font(.caption)
                .foregroundColor(Sky.textSecondary.opacity(0.7))
        }
    }

    private var todoList: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                let pending = items.filter { !$0.isCompleted }
                if !pending.isEmpty {
                    sectionHeader("未完成")
                    ForEach(pending) { item in
                        todoRow(item: item)
                    }
                }

                let completed = items.filter { $0.isCompleted }
                if showCompleted && !completed.isEmpty {
                    sectionHeader("已完成")
                    ForEach(completed) { item in
                        todoRow(item: item)
                    }
                }
            }
            .padding(.bottom, 20)
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundColor(Sky.text)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    private func todoRow(item: NudgeItem) -> some View {
        HStack(spacing: 14) {
            Button {
                toggleCompletion(item)
            } label: {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundColor(item.isCompleted ? Sky.success : Sky.textSecondary.opacity(0.5))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .strikethrough(item.isCompleted)
                    .foregroundColor(item.isCompleted ? Sky.textSecondary : Sky.text)

                if let date = item.startDate {
                    Text(DateHelper.displayDate(date))
                        .font(.caption)
                        .foregroundColor(Sky.textSecondary)
                }
            }

            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
    }

    private func loadTodos() async {
        isLoading = true
        let reminders = await calendarService.fetchReminders(includeCompleted: showCompleted)
        items = reminders.map { NudgeItem.from(reminder: $0) }
        isLoading = false
    }

    private func toggleCompletion(_ item: NudgeItem) {
        try? calendarService.completeReminder(identifier: item.id)
        Task { await loadTodos() }
    }
}
