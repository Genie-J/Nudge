import SwiftUI
import PhotosUI

struct VoiceInputView: View {
    @StateObject private var speechService = SpeechService()
    @State private var parsedResult: LLMParseResponse?
    @State private var isParsing = false
    @State private var error: String?
    @State private var showSuccess = false
    @State private var showSettings = false
    @State private var permissionsGranted = false

    // Text input
    @State private var textInput: String = ""
    @State private var showTextInput = false
    @FocusState private var textFieldFocused: Bool

    // Image picker
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var selectedImageData: Data?
    @State private var selectedImagePreview: UIImage?

    private let calendarService = CalendarService()

    var body: some View {
        NavigationStack {
            ZStack {
                // Sky background
                Sky.backgroundGradient
                    .ignoresSafeArea()

                VStack(spacing: 28) {
                    Spacer()

                    // Transcript display (voice)
                    if !speechService.transcript.isEmpty || speechService.isRecording {
                        transcriptView
                    }

                    // Image preview
                    if let preview = selectedImagePreview {
                        imagePreviewView(preview)
                    }

                    // Text input field
                    if showTextInput {
                        textInputView
                    }

                    // Parsed result card
                    if let _ = parsedResult {
                        ConfirmCardView(
                            parsed: Binding(
                                get: { parsedResult ?? LLMParseResponse.empty },
                                set: { parsedResult = $0 }
                            ),
                            parentSpeechService: speechService,
                            onConfirm: { modified in confirmEvent(modified) },
                            onCancel: {
                                parsedResult = nil
                                selectedImagePreview = nil
                                selectedImageData = nil
                            }
                        )
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    Spacer()

                    // Input buttons row
                    inputButtonsRow

                    // Hint text
                    Text(hintText)
                        .font(.caption)
                        .foregroundColor(Sky.textSecondary)
                        .padding(.bottom, 24)
                }
                .padding()

                // Success overlay
                if showSuccess {
                    successOverlay
                }
            }
            .navigationTitle("Nudge")
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundColor(Sky.textSecondary)
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .alert("提示", isPresented: .init(
                get: { error != nil },
                set: { if !$0 { error = nil } }
            )) {
                Button("好的") { error = nil }
            } message: {
                Text(error ?? "")
            }
            .task {
                permissionsGranted = await speechService.requestPermissions()
                _ = try? await calendarService.requestCalendarAccess()
                _ = try? await calendarService.requestRemindersAccess()
            }
            .onChange(of: selectedPhoto) { _ in
                handlePhotoSelection()
            }
        }
    }

    // MARK: - Subviews

    private var transcriptView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if speechService.isRecording {
                    Circle()
                        .fill(Sky.dawn)
                        .frame(width: 8, height: 8)
                        .breathing(intensity: 0.3, duration: 1.0)
                    Text("正在听...")
                        .font(.caption)
                        .foregroundColor(Sky.textSecondary)
                }
                Spacer()
            }

            Text(speechService.transcript.isEmpty ? "请开始说话..." : speechService.transcript)
                .font(.title3)
                .foregroundColor(speechService.transcript.isEmpty ? Sky.textSecondary : Sky.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(20)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var textInputView: some View {
        HStack(spacing: 10) {
            TextField("粘贴或输入日程信息...", text: $textInput, axis: .vertical)
                .font(.body)
                .lineLimit(1...5)
                .focused($textFieldFocused)

            Button {
                guard !textInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                parseTranscript(textInput)
                showTextInput = false
                textFieldFocused = false
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Sky.micGradient)
            }
            .disabled(textInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isParsing)
        }
        .padding(14)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func imagePreviewView(_ image: UIImage) -> some View {
        VStack(spacing: 8) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxHeight: 200)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            if isParsing {
                HStack(spacing: 6) {
                    ProgressView()
                        .tint(Sky.accent)
                    Text("正在识别截图内容...")
                        .font(.caption)
                        .foregroundColor(Sky.textSecondary)
                }
            }
        }
        .padding(16)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .transition(.scale.combined(with: .opacity))
    }

    private var inputButtonsRow: some View {
        HStack(spacing: 24) {
            // Screenshot button
            PhotosPicker(selection: $selectedPhoto, matching: .screenshots) {
                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(Sky.soft)
                            .frame(width: 52, height: 52)
                        Image(systemName: "photo")
                            .font(.system(size: 20))
                            .foregroundColor(Sky.accent)
                    }
                    Text("截图")
                        .font(.caption2)
                        .foregroundColor(Sky.textSecondary)
                }
            }
            .disabled(isParsing)

            // Microphone button (main)
            Button {
                handleMicTap()
            } label: {
                ZStack {
                    Circle()
                        .fill(
                            (speechService.isRecording ? Sky.recordingGradient : Sky.micGradient)
                        )
                        .frame(width: 90, height: 90)
                        .glow(
                            speechService.isRecording ? Sky.dawn : Sky.day,
                            radius: 40,
                            breathing: true,
                            breathDuration: speechService.isRecording ? 1.5 : 3.0
                        )
                        .breathing(
                            intensity: speechService.isRecording ? 0.08 : 0.05,
                            duration: speechService.isRecording ? 1.5 : 3.0
                        )
                        .shadow(
                            color: (speechService.isRecording ? Sky.dawn : Sky.day).opacity(0.35),
                            radius: 24, y: 8
                        )

                    if isParsing {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(1.2)
                    } else {
                        Image(systemName: speechService.isRecording ? "stop.fill" : "mic.fill")
                            .font(.system(size: 30, weight: .medium))
                            .foregroundColor(.white)
                    }
                }
            }
            .disabled(isParsing || !permissionsGranted)

            // Text input button
            Button {
                withAnimation(.spring(response: 0.3)) {
                    showTextInput.toggle()
                    if showTextInput {
                        textFieldFocused = true
                    } else {
                        textFieldFocused = false
                    }
                }
            } label: {
                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(showTextInput ? Sky.accent.opacity(0.15) : Sky.soft)
                            .frame(width: 52, height: 52)
                        Image(systemName: "keyboard")
                            .font(.system(size: 20))
                            .foregroundColor(Sky.accent)
                    }
                    Text("文字")
                        .font(.caption2)
                        .foregroundColor(Sky.textSecondary)
                }
            }
            .disabled(isParsing)
        }
    }

    private var hintText: String {
        if !permissionsGranted {
            return "请在设置中允许语音识别和麦克风权限"
        }
        if isParsing {
            return "正在理解内容..."
        }
        if speechService.isRecording {
            return "说完后点击停止"
        }
        return "语音、截图、或文字输入你的日程"
    }

    private var successOverlay: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(Sky.success)
            Text("已添加")
                .font(.headline)
                .foregroundColor(Sky.text)
        }
        .padding(32)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .breathing(intensity: 0.02, duration: 1.5)
        .transition(.scale.combined(with: .opacity))
    }

    // MARK: - Actions

    private func handleMicTap() {
        if speechService.isRecording {
            speechService.stopRecording()
            if !speechService.transcript.isEmpty {
                parseTranscript(speechService.transcript)
            }
        } else {
            parsedResult = nil
            selectedImagePreview = nil
            selectedImageData = nil
            do {
                try speechService.startRecording()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func handlePhotoSelection() {
        guard let item = selectedPhoto else { return }
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self) else {
                error = "无法读取图片"
                return
            }
            guard let uiImage = UIImage(data: data) else {
                error = "无法解析图片"
                return
            }

            // Compress to JPEG for smaller payload
            guard let jpegData = uiImage.jpegData(compressionQuality: 0.8) else {
                error = "图片处理失败"
                return
            }

            await MainActor.run {
                withAnimation(.spring(response: 0.3)) {
                    selectedImagePreview = uiImage
                    selectedImageData = jpegData
                    parsedResult = nil
                    speechService.transcript = ""
                }
            }

            // Parse image
            await parseImage(jpegData)

            // Reset picker so same image can be selected again
            await MainActor.run {
                selectedPhoto = nil
            }
        }
    }

    private func parseImage(_ imageData: Data) async {
        guard let apiKey = APIKeyService.load() else {
            await MainActor.run {
                error = "请先在设置中输入 Gemini API Key"
                showSettings = true
            }
            return
        }

        await MainActor.run { isParsing = true }
        let llm = LLMService(apiKey: apiKey)

        do {
            let result = try await llm.parseImage(imageData: imageData)
            await MainActor.run {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                    parsedResult = result
                }
                isParsing = false
            }
        } catch {
            await MainActor.run {
                self.error = error.localizedDescription
                isParsing = false
            }
        }
    }

    private func parseTranscript(_ text: String) {
        guard let apiKey = APIKeyService.load() else {
            error = "请先在设置中输入 Gemini API Key"
            showSettings = true
            return
        }

        isParsing = true
        let llm = LLMService(apiKey: apiKey)

        Task {
            do {
                let result = try await llm.parse(text: text)
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                    parsedResult = result
                }
            } catch {
                self.error = error.localizedDescription
            }
            isParsing = false
            textInput = ""
        }
    }

    private func confirmEvent(_ parsed: LLMParseResponse) {
        do {
            _ = try calendarService.create(from: parsed)
            withAnimation(.spring(response: 0.4)) {
                showSuccess = true
                parsedResult = nil
                selectedImagePreview = nil
                selectedImageData = nil
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                withAnimation {
                    showSuccess = false
                    speechService.transcript = ""
                    textInput = ""
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
