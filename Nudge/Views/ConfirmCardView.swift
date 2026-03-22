import SwiftUI

struct ConfirmCardView: View {
    @Binding var parsed: LLMParseResponse
    var parentSpeechService: SpeechService?
    let onConfirm: (LLMParseResponse) -> Void
    let onCancel: () -> Void

    @StateObject private var speechService = SpeechService()
    @State private var isModifying = false
    @State private var modifyError: String?
    @State private var showDatePicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Type badge
            HStack {
                Label(
                    parsed.type == .event ? "日程" : "待办",
                    systemImage: parsed.type == .event ? "calendar" : "checklist"
                )
                .font(.caption)
                .fontWeight(.medium)
                .foregroundColor(parsed.type == .event ? Sky.accent : Sky.todo)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    (parsed.type == .event ? Sky.accent : Sky.todo).opacity(0.1),
                    in: Capsule()
                )

                Spacer()
            }

            // Event details
            displayMode

            // Voice correction area
            voiceCorrectionBar

            // Error message
            if let err = modifyError {
                Text(err)
                    .font(.caption)
                    .foregroundColor(.red)
                    .transition(.opacity)
            }

            // Action buttons
            HStack(spacing: 12) {
                Button {
                    onCancel()
                } label: {
                    Text("取消")
                        .foregroundColor(Sky.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .background(Sky.soft, in: RoundedRectangle(cornerRadius: 12))

                Button {
                    onConfirm(parsed)
                } label: {
                    Text("确认添加")
                        .fontWeight(.semibold)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .background(Sky.micGradient, in: RoundedRectangle(cornerRadius: 12))
                .disabled(isModifying)
            }
        }
        .padding(20)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .shadow(color: Sky.day.opacity(0.1), radius: 16, y: 6)
    }

    // MARK: - Display Mode

    private var displayMode: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("标题", text: $parsed.title)
                .font(.title3)
                .fontWeight(.semibold)
                .foregroundColor(Sky.text)

            // Time row — tap to toggle DatePicker
            Button {
                withAnimation(.spring(response: 0.3)) {
                    if parsed.startDate == nil {
                        parsed.startDate = Date()
                        if parsed.type == .event {
                            parsed.endDate = Date().addingTimeInterval(3600)
                        }
                    }
                    showDatePicker.toggle()
                }
            } label: {
                if let startDate = parsed.startDate {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "clock")
                            .foregroundColor(showDatePicker ? Sky.accent : Sky.textSecondary)
                            .frame(width: 20)
                        Text(formatDateRange(start: startDate))
                            .font(.subheadline)
                            .foregroundColor(showDatePicker ? Sky.accent : Sky.text)
                    }
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "clock")
                            .foregroundColor(Sky.textSecondary.opacity(0.5))
                            .frame(width: 20)
                        Text("点击设定时间")
                            .font(.subheadline)
                            .foregroundColor(Sky.accent.opacity(0.8))
                    }
                }
            }
            .buttonStyle(.plain)

            if showDatePicker, parsed.startDate != nil {
                VStack(spacing: 12) {
                    Toggle("全天", isOn: $parsed.isAllDay)
                        .font(.subheadline)
                        .tint(Sky.accent)
                        .onChange(of: parsed.isAllDay) { allDay in
                            if allDay {
                                parsed.startDate = Calendar.current.startOfDay(for: parsed.startDate ?? Date())
                                parsed.endDate = Calendar.current.date(byAdding: .day, value: 1, to: parsed.startDate!)
                            } else if let start = parsed.startDate {
                                let cal = Calendar.current
                                var comps = cal.dateComponents([.year, .month, .day], from: start)
                                comps.hour = 9; comps.minute = 0
                                parsed.startDate = cal.date(from: comps)
                                parsed.endDate = parsed.startDate?.addingTimeInterval(3600)
                            }
                        }

                    DatePicker(
                        parsed.type == .event ? "开始" : "时间",
                        selection: Binding(
                            get: { parsed.startDate ?? Date() },
                            set: { parsed.startDate = $0 }
                        ),
                        displayedComponents: parsed.isAllDay ? [.date] : [.date, .hourAndMinute]
                    )
                    .font(.subheadline)
                    .tint(Sky.accent)

                    if parsed.type == .event && !parsed.isAllDay {
                        DatePicker(
                            "结束",
                            selection: Binding(
                                get: { parsed.endDate ?? (parsed.startDate ?? Date()).addingTimeInterval(3600) },
                                set: { parsed.endDate = $0 }
                            ),
                            in: (parsed.startDate ?? Date())...,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        .font(.subheadline)
                        .tint(Sky.accent)
                    }
                }
                .padding(12)
                .background(Sky.soft, in: RoundedRectangle(cornerRadius: 12))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if let loc = parsed.location, !loc.isEmpty {
                detailRow(icon: "location", text: loc)
            }

            if parsed.recurrenceFrequency != nil {
                detailRow(icon: "repeat", text: recurrenceText())
            }

            detailRow(icon: "bell", text: reminderDisplayText(parsed.reminderMinutes))
        }
    }

    // MARK: - Voice Correction

    private var voiceCorrectionBar: some View {
        VStack(spacing: 8) {
            // Transcript while recording
            if speechService.isRecording || !speechService.transcript.isEmpty {
                HStack(spacing: 6) {
                    if speechService.isRecording {
                        Circle()
                            .fill(Sky.dawn)
                            .frame(width: 6, height: 6)
                            .breathing(intensity: 0.3, duration: 1.0)
                    }
                    Text(speechService.transcript.isEmpty ? "请说出要修改的内容..." : speechService.transcript)
                        .font(.caption)
                        .foregroundColor(speechService.transcript.isEmpty ? Sky.textSecondary : Sky.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Sky.soft, in: RoundedRectangle(cornerRadius: 10))
                .transition(.opacity)
            }

            // Mic button row
            HStack {
                Text(speechService.isRecording ? "说完点击停止" : isModifying ? "正在修改..." : "语音修改")
                    .font(.caption)
                    .foregroundColor(Sky.textSecondary)

                Spacer()

                Button {
                    handleVoiceCorrection()
                } label: {
                    ZStack {
                        Circle()
                            .fill(speechService.isRecording ? AnyShapeStyle(Sky.recordingGradient) : AnyShapeStyle(Sky.accent.opacity(0.12)))
                            .frame(width: 40, height: 40)

                        if isModifying {
                            ProgressView()
                                .tint(Sky.accent)
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: speechService.isRecording ? "stop.fill" : "mic.fill")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(speechService.isRecording ? .white : Sky.accent)
                        }
                    }
                }
                .disabled(isModifying)
            }
        }
        .padding(12)
        .background(Sky.soft.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - Actions

    private func handleVoiceCorrection() {
        if speechService.isRecording {
            speechService.stopRecording()
            let transcript = speechService.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !transcript.isEmpty else { return }
            applyVoiceModification(transcript)
        } else {
            modifyError = nil
            speechService.transcript = ""
            // Stop parent's recording first to avoid dual-tap crash on audioEngine
            parentSpeechService?.stopRecording()
            do {
                try speechService.startRecording()
            } catch {
                modifyError = error.localizedDescription
            }
        }
    }

    private func applyVoiceModification(_ instruction: String) {
        guard let apiKey = APIKeyService.load() else {
            modifyError = "API Key 未设置"
            return
        }

        isModifying = true
        let llm = LLMService(apiKey: apiKey)

        Task {
            do {
                let modified = try await llm.modify(current: parsed, instruction: instruction)
                await MainActor.run {
                    withAnimation(.spring(response: 0.3)) {
                        parsed = modified
                    }
                    speechService.transcript = ""
                    isModifying = false
                }
            } catch {
                await MainActor.run {
                    modifyError = error.localizedDescription
                    isModifying = false
                    speechService.transcript = ""
                }
            }
        }
    }

    // MARK: - Helpers

    private func detailRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(Sky.textSecondary)
                .frame(width: 20)
            Text(text)
                .font(.subheadline)
                .foregroundColor(Sky.text)
        }
    }

    private func formatDateRange(start: Date) -> String {
        if parsed.isAllDay {
            return DateHelper.displayDateOnly(start) + " (全天)"
        }
        var text = DateHelper.displayDate(start)
        if parsed.type == .event, let end = parsed.endDate {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            text += " - " + formatter.string(from: end)
        }
        return text
    }

    private func recurrenceText() -> String {
        guard let freq = parsed.recurrenceFrequency?.lowercased() else { return "" }
        let interval = parsed.recurrenceInterval
        switch freq {
        case "daily": return interval == 1 ? "每天重复" : "每\(interval)天重复"
        case "weekly": return interval == 1 ? "每周重复" : "每\(interval)周重复"
        case "monthly": return interval == 1 ? "每月重复" : "每\(interval)个月重复"
        case "yearly": return interval == 1 ? "每年重复" : "每\(interval)年重复"
        default: return "\(freq)重复"
        }
    }

    private func reminderDisplayText(_ minutes: Int) -> String {
        if minutes == 0 { return "事件发生时提醒" }
        if minutes < 60 { return "提前\(minutes)分钟提醒" }
        if minutes == 60 { return "提前1小时提醒" }
        if minutes == 120 { return "提前2小时提醒" }
        if minutes == 1440 { return "提前1天提醒" }
        let hours = minutes / 60
        return "提前\(hours)小时提醒"
    }
}
