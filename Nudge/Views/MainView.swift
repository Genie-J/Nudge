import SwiftUI
import EventKit

struct MainView: View {
    @State private var selectedTab = 0
    @State private var showSettings = false

    var body: some View {
        TabView(selection: $selectedTab) {
            VoiceInputView()
                .tabItem {
                    Label("说一句", systemImage: "mic.fill")
                }
                .tag(0)

            ScheduleView()
                .tabItem {
                    Label("日程", systemImage: "calendar")
                }
                .tag(1)

            TodoView()
                .tabItem {
                    Label("待办", systemImage: "checklist")
                }
                .tag(2)
        }
        .tint(Sky.accent)
        .onAppear {
            // Check if API key is set, show settings if not
            if !APIKeyService.hasKey {
                showSettings = true
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
    }
}

// MARK: - Settings View

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var apiKey: String = ""
    @State private var showKey = false
    @State private var saved = false

    // Calendar selection
    private let calendarService = CalendarService()
    @State private var eventCalendars: [EKCalendar] = []
    @State private var reminderCalendars: [EKCalendar] = []
    @State private var selectedEventCalendarId: String = ""
    @State private var selectedReminderCalendarId: String = ""

    var body: some View {
        NavigationStack {
            Form {
                // MARK: - Calendar Selection
                Section {
                    Picker("日程日历", selection: $selectedEventCalendarId) {
                        ForEach(eventCalendars, id: \.calendarIdentifier) { cal in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(Color(cgColor: cal.cgColor))
                                    .frame(width: 10, height: 10)
                                Text(cal.title)
                            }
                            .tag(cal.calendarIdentifier)
                        }
                    }
                    .onChange(of: selectedEventCalendarId) { _ in
                        CalendarService.saveSelectedEventCalendar(selectedEventCalendarId)
                    }

                    Picker("待办日历", selection: $selectedReminderCalendarId) {
                        ForEach(reminderCalendars, id: \.calendarIdentifier) { cal in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(Color(cgColor: cal.cgColor))
                                    .frame(width: 10, height: 10)
                                Text(cal.title)
                            }
                            .tag(cal.calendarIdentifier)
                        }
                    }
                    .onChange(of: selectedReminderCalendarId) { _ in
                        CalendarService.saveSelectedReminderCalendar(selectedReminderCalendarId)
                    }
                } header: {
                    Text("写入日历")
                } footer: {
                    Text("选择新建日程和待办写入的目标日历。如果你的飞书日历已同步到 iPhone，这里会自动出现。")
                }

                // MARK: - API Key
                Section {
                    HStack {
                        if showKey {
                            TextField("AIza...", text: $apiKey)
                                .font(.system(.body, design: .monospaced))
                        } else {
                            SecureField("AIza...", text: $apiKey)
                        }
                        Button {
                            showKey.toggle()
                        } label: {
                            Image(systemName: showKey ? "eye.slash" : "eye")
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Text("Gemini API Key")
                } footer: {
                    Text("API Key 安全存储在设备 Keychain 中。可在 Google AI Studio 获取免费 Key。")
                }

                Section {
                    Button("保存") {
                        guard !apiKey.isEmpty else { return }
                        try? APIKeyService.save(apiKey: apiKey)
                        saved = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            dismiss()
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .disabled(apiKey.isEmpty)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .overlay {
                if saved {
                    VStack {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 48))
                            .foregroundColor(.green)
                        Text("已保存")
                            .font(.headline)
                    }
                    .padding(24)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .onAppear {
                apiKey = APIKeyService.load() ?? ""
                loadCalendars()
            }
        }
    }

    private func loadCalendars() {
        eventCalendars = calendarService.writableEventCalendars()
        reminderCalendars = calendarService.writableReminderCalendars()
        selectedEventCalendarId = calendarService.selectedEventCalendar()?.calendarIdentifier ?? ""
        selectedReminderCalendarId = calendarService.selectedReminderCalendar()?.calendarIdentifier ?? ""
    }
}
