import SwiftUI
import Translation

/// 存 TranslationSession 的容器。TranslationSession 本身不是 Sendable，
/// 直接放 @State 里再传进 Task 会被 Swift 6 严格并发拦住；用一个
/// @unchecked Sendable 的 holder 中转，session 只在详情页出现后由
/// .translationTask 写入一次，翻译按钮读到它才可用。
private final class TranslationSessionHolder: @unchecked Sendable {
    var session: TranslationSession?
}

/// 邮件详情页：发件人、主题、时间、正文；翻译是真实功能（Apple Translation 框架，设备端）。
struct MessageDetailView: View {
    let message: MailMessage
    let provider: MockMailProvider

    @State private var bodyText = ""
    @State private var translatedText: String?
    @State private var isShowingTranslation = false
    @State private var sessionHolder = TranslationSessionHolder()
    @State private var translationError: String?

    private var isBodyChinese: Bool {
        let letters = bodyText.unicodeScalars.filter { !$0.properties.isWhitespace }
        guard !letters.isEmpty else { return true }
        let cjkCount = letters.filter { isCJK($0) }.count
        return cjkCount * 2 >= letters.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(message.senderName)
                    .font(.headline)
                Text(message.senderAddress)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(Self.dateText(for: message.date))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Divider()
                Text(bodyText)
                    .font(.body)
                if isShowingTranslation, let translatedText {
                    Divider()
                    Label("翻译（简体中文）", systemImage: "translate")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(translatedText)
                        .font(.body)
                }
                if let translationError {
                    Text(translationError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle(message.subject)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(isShowingTranslation ? "收起" : "翻译") {
                    if isShowingTranslation {
                        isShowingTranslation = false
                    } else {
                        translate()
                    }
                }
                .disabled(isBodyChinese || sessionHolder.session == nil)
            }
        }
        .task {
            do {
                bodyText = try await provider.fetchBody(id: message.id)
            } catch {
                bodyText = message.body
            }
        }
        .translationTask(
            TranslationSession.Configuration(
                source: nil,
                target: Locale.Language(identifier: "zh-Hans")
            )
        ) { session in
            sessionHolder.session = session
        }
    }

    private func translate() {
        translationError = nil
        // Task.detached：翻译在非隔离上下文里跑，TranslationSession 不经过
        // 主线程中转，Swift 6 严格并发才放行；UI 更新用 MainActor.run 回主线程。
        let text = bodyText
        let holder = sessionHolder
        Task.detached {
            guard let session = holder.session else { return }
            do {
                let response = try await session.translate(text)
                await MainActor.run {
                    translatedText = response.targetText
                    isShowingTranslation = true
                }
            } catch {
                await MainActor.run {
                    translationError = "翻译失败：\(error.localizedDescription)"
                }
            }
        }
    }

    private func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        let v = scalar.value
        return (0x4E00...0x9FFF).contains(v)
            || (0x3400...0x4DBF).contains(v)
            || (0x3000...0x30FF).contains(v)
            || (0xFF00...0xFFEF).contains(v)
    }

    private static func dateText(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.locale = Locale(identifier: "zh_CN")
        return formatter.string(from: date)
    }
}
