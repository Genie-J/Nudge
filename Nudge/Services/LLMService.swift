import Foundation

/// Calls Qwen API (DashScope OpenAI-compatible) to parse natural language input into structured event data.
class LLMService {
    private let apiKey: String
    private let model: String
    private let baseURL = "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions"

    init(apiKey: String, model: String = "qwen3-vl-flash") {
        self.apiKey = apiKey
        self.model = model
    }

    /// Parse natural language into a structured event/todo
    func parse(text: String, now: Date = Date(), timeZone: TimeZone = .current) async throws -> LLMParseResponse {
        let systemPrompt = LLMPrompt.system()
        let userMessage = LLMPrompt.user(input: text, now: now, timeZone: timeZone)

        let requestBody: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userMessage]
            ],
            "max_tokens": 1024,
            "temperature": 0.1,
            "response_format": ["type": "json_object"]
        ]

        let rawText = try await callAPI(body: requestBody)

        guard let dict = Self.extractJSON(from: rawText) else {
            throw LLMError.parseError("LLM 返回的不是有效 JSON：\(rawText.prefix(300))")
        }

        return LLMParseResponse.from(json: dict, referenceDate: now, timeZone: timeZone)
    }

    /// Apply a voice modification to an existing parsed result
    func modify(current: LLMParseResponse, instruction: String, now: Date = Date(), timeZone: TimeZone = .current) async throws -> LLMParseResponse {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone

        // Build current event as JSON so LLM can easily preserve fields
        var currentJSON: [String: Any] = [
            "type": current.type == .event ? "event" : "todo",
            "title": current.title,
            "isAllDay": current.isAllDay,
            "reminderMinutes": current.reminderMinutes
        ]
        if let d = current.startDate { currentJSON["startDate"] = formatter.string(from: d) }
        if let d = current.endDate { currentJSON["endDate"] = formatter.string(from: d) }
        if let loc = current.location { currentJSON["location"] = loc }
        if let notes = current.notes { currentJSON["notes"] = notes }
        if let priority = current.priority { currentJSON["priority"] = priority }
        if let freq = current.recurrenceFrequency {
            currentJSON["recurrence"] = ["frequency": freq, "interval": current.recurrenceInterval]
        }

        let currentJSONString: String
        if let jsonData = try? JSONSerialization.data(withJSONObject: currentJSON, options: [.prettyPrinted]),
           let str = String(data: jsonData, encoding: .utf8) {
            currentJSONString = str
        } else {
            currentJSONString = "\(currentJSON)"
        }

        let systemPrompt = """
        你是一个日程助手。用户已经创建了一个事项，现在要用语音修改其中的部分信息。

        重要规则：
        1. 我会给你当前事项的完整 JSON，你必须在它的基础上修改，然后原样返回所有字段。
        2. 只改用户说要改的字段，其他字段原封不动复制回来。
        3. 日期必须用 ISO 8601 格式，例如 "2026-03-20T15:00:00+08:00"。
        4. 只返回 JSON，不加任何解释文字。
        5. 字段名必须和输入的 JSON 保持一致：type, title, startDate, endDate, location, isAllDay, reminderMinutes, notes, priority, recurrence。
        """

        let nowString = formatter.string(from: now)
        let weekdayFormatter = DateFormatter()
        weekdayFormatter.locale = Locale(identifier: "zh_CN")
        weekdayFormatter.dateFormat = "yyyy年M月d日 EEEE"
        let dateDesc = weekdayFormatter.string(from: now)

        let userMessage = """
        当前时间：\(nowString)
        今天是：\(dateDesc)
        时区：\(timeZone.identifier)

        当前事项 JSON：
        \(currentJSONString)

        用户语音指令：\(instruction)
        """

        let requestBody: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userMessage]
            ],
            "max_tokens": 1024,
            "temperature": 0.1,
            "response_format": ["type": "json_object"]
        ]

        let rawText = try await callAPI(body: requestBody)

        guard let dict = Self.extractJSON(from: rawText) else {
            throw LLMError.parseError("LLM 返回的不是有效 JSON：\(rawText.prefix(300))")
        }

        let updateResult = LLMParseResponse.from(json: dict, referenceDate: now, timeZone: timeZone)
        return Self.merge(original: current, update: updateResult)
    }

    /// Parse an image (screenshot) into a structured event/todo
    func parseImage(imageData: Data, mimeType: String = "image/jpeg", now: Date = Date(), timeZone: TimeZone = .current) async throws -> LLMParseResponse {
        let systemPrompt = LLMPrompt.system()
        let userMessage = LLMPrompt.user(input: "请从这张截图中提取日程/待办信息", now: now, timeZone: timeZone)
        let base64Image = imageData.base64EncodedString()
        let imageURL = "data:\(mimeType);base64,\(base64Image)"

        let requestBody: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": [
                    ["type": "text", "text": userMessage],
                    ["type": "image_url", "image_url": ["url": imageURL]]
                ]]
            ],
            "max_tokens": 2048,
            "temperature": 0.1
        ]

        let rawText = try await callAPI(body: requestBody)

        guard let dict = Self.extractJSON(from: rawText) else {
            throw LLMError.parseError("截图识别失败，请重试。原始响应：\(rawText.prefix(500))")
        }

        return LLMParseResponse.from(json: dict, referenceDate: now, timeZone: timeZone)
    }

    /// Merge LLM's modification result with the original, so no fields get lost.
    /// If LLM returned a default/empty value but the original had real data, keep the original.
    private static func merge(original: LLMParseResponse, update: LLMParseResponse) -> LLMParseResponse {
        var result = update
        if result.title == "未命名事项" && original.title != "未命名事项" {
            result.title = original.title
        }
        if result.startDate == nil && original.startDate != nil {
            result.startDate = original.startDate
        }
        if result.endDate == nil && original.endDate != nil {
            result.endDate = original.endDate
        }
        if result.location == nil && original.location != nil {
            result.location = original.location
        }
        if result.notes == nil && original.notes != nil {
            result.notes = original.notes
        }
        if result.priority == nil && original.priority != nil {
            result.priority = original.priority
        }
        if result.recurrenceFrequency == nil && original.recurrenceFrequency != nil {
            result.recurrenceFrequency = original.recurrenceFrequency
            result.recurrenceInterval = original.recurrenceInterval
        }
        return result
    }

    /// Extract JSON dictionary from LLM response text — handles markdown wrapping, extra text, encoding issues.
    static func extractJSON(from text: String) -> [String: Any]? {
        // Helper: try parsing a string as JSON dict
        func tryParse(_ s: String) -> [String: Any]? {
            guard let data = s.data(using: .utf8) else { return nil }
            if let dict = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [String: Any] {
                return dict
            }
            if let arr = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [[String: Any]],
               let first = arr.first {
                return first
            }
            return nil
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. MOST ROBUST: find first { and last }, extract and parse.
        //    This bypasses any markdown wrapping, extra text, invisible chars.
        if let startIdx = trimmed.firstIndex(of: "{"),
           let endIdx = trimmed.lastIndex(of: "}"),
           startIdx < endIdx {
            let jsonSubstring = String(trimmed[startIdx...endIdx])
            if let dict = tryParse(jsonSubstring) { return dict }
        }

        // 2. Try direct parse after stripping markdown
        var cleaned = trimmed
        // Strip markdown code fences (various formats)
        for prefix in ["```json", "```JSON", "```"] {
            if cleaned.hasPrefix(prefix) {
                cleaned = String(cleaned.dropFirst(prefix.count))
                break
            }
        }
        if cleaned.hasSuffix("```") {
            cleaned = String(cleaned.dropLast(3))
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if let dict = tryParse(cleaned) { return dict }

        // 3. Try array bracket extraction [...]
        if let startIdx = trimmed.firstIndex(of: "["),
           let endIdx = trimmed.lastIndex(of: "]"),
           startIdx < endIdx {
            let arrSubstring = String(trimmed[startIdx...endIdx])
            if let dict = tryParse(arrSubstring) { return dict }
        }

        return nil
    }

    /// Strip markdown code block wrappers (kept for test compatibility)
    static func stripMarkdownCodeBlock(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.hasPrefix("```json") {
            result = String(result.dropFirst("```json".count))
        } else if result.hasPrefix("```") {
            result = String(result.dropFirst("```".count))
        }
        if result.hasSuffix("```") {
            result = String(result.dropLast("```".count))
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - API Call

    /// Unified API call method for all Qwen requests
    private func callAPI(body: [String: Any]) async throws -> String {
        let url = URL(string: baseURL)!

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw LLMError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            let errorBody = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw LLMError.apiError(statusCode: httpResponse.statusCode, message: errorBody)
        }

        let chatResponse = try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
        guard let content = chatResponse.choices.first?.message.content else {
            throw LLMError.noTextContent
        }

        return content
    }

    // MARK: - OpenAI-Compatible Response Types

    private struct ChatCompletionResponse: Codable {
        let choices: [Choice]

        struct Choice: Codable {
            let message: Message
        }

        struct Message: Codable {
            let content: String?
        }
    }

    // MARK: - Errors

    enum LLMError: LocalizedError {
        case invalidResponse
        case apiError(statusCode: Int, message: String)
        case noTextContent
        case parseError(String)

        var errorDescription: String? {
            switch self {
            case .invalidResponse: return "无效的 API 响应"
            case .apiError(let code, let msg): return "API 错误 (\(code)): \(msg)"
            case .noTextContent: return "API 响应中没有文本内容"
            case .parseError(let detail): return "解析失败: \(detail)"
            }
        }
    }
}
