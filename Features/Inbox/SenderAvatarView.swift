import CryptoKit
import SwiftUI

/// 发件人圆形头像。
///
/// 远程头像来源（按顺序，全部免费）：
/// 1. Gravatar（邮箱 MD5，`d=404`，没头像就 404，继续往下试）；
/// 2. 发件域名 `apple-touch-icon.png`，再试 `favicon.ico`；
/// 3. 都拿不到：首字母 + 按邮箱哈希的稳定配色圆。
///
/// 不做 BIMI：BIMI 标志是 SVG，SwiftUI 没有系统 SVG 渲染，
/// 且要先查 DNS TXT 记录，超出本任务范围（见 TASK-007 汇报）。
/// 远程头像只在设置里「加载远程头像」打开时才取；图片走
/// URLSession 共享缓存 + 内存缓存，不存文件。
/// 隐私注意：取 Gravatar 会把邮箱 MD5 发给 Gravatar，
/// 取 favicon 会把发件域名发给对方服务器；介意就关掉开关。
struct SenderAvatarView: View {
    let email: String
    let name: String
    var size: CGFloat = 44

    @AppStorage("loadRemoteAvatars") private var loadRemoteAvatars = true
    /// 演示模式（TASK-017）：开着时不取远程头像，只显示首字母色块，
    /// 不把虚构邮箱的 MD5 发给 Gravatar。
    @AppStorage("demoMode") private var demoMode = true
    @State private var uiImage: UIImage?

    private static let memoryCache = NSCache<NSString, UIImage>()

    var body: some View {
        ZStack {
            if let uiImage {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Circle()
                    .fill(Self.color(for: email))
                Text(initial)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .task(id: email) {
            await load()
        }
    }

    private var initial: String {
        let source = name.isEmpty ? email : name
        let trimmed = source.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }

    /// 按邮箱哈希取稳定配色：同一发件人永远同一颜色。
    static func color(for email: String) -> Color {
        let palette: [Color] = [
            Color(red: 0.35, green: 0.55, blue: 0.85),
            Color(red: 0.85, green: 0.45, blue: 0.35),
            Color(red: 0.35, green: 0.65, blue: 0.50),
            Color(red: 0.65, green: 0.45, blue: 0.80),
            Color(red: 0.90, green: 0.60, blue: 0.25),
            Color(red: 0.45, green: 0.65, blue: 0.75),
            Color(red: 0.80, green: 0.45, blue: 0.60),
            Color(red: 0.55, green: 0.60, blue: 0.40),
        ]
        var hash = 5381
        for scalar in email.lowercased().unicodeScalars {
            hash = ((hash << 5) &+ hash) &+ Int(scalar.value)
        }
        return palette[abs(hash) % palette.count]
    }

    private func load() async {
        guard !demoMode else { return }
        guard loadRemoteAvatars else { return }
        let cleanEmail = email.trimmingCharacters(in: .whitespaces).lowercased()
        guard !cleanEmail.isEmpty else { return }
        if let cached = Self.memoryCache.object(forKey: cleanEmail as NSString) {
            uiImage = cached
            return
        }
        // 1. Gravatar
        let md5 = Self.md5Hex(cleanEmail)
        if let image = await Self.fetchImage(
            from: URL(string: "https://www.gravatar.com/avatar/\(md5)?d=404&s=128")
        ) {
            set(image, for: cleanEmail)
            return
        }
        // 2. 发件域名 favicon
        if let domain = cleanEmail.split(separator: "@").last.map(String.init) {
            for path in ["apple-touch-icon.png", "favicon.ico"] {
                if let image = await Self.fetchImage(
                    from: URL(string: "https://\(domain)/\(path)")
                ) {
                    set(image, for: cleanEmail)
                    return
                }
            }
        }
    }

    private func set(_ image: UIImage, for key: String) {
        Self.memoryCache.setObject(image, forKey: key as NSString)
        uiImage = image
    }

    /// 只接受 HTTP 200 且能解成图片的响应；其余一律 nil，交给下一来源。
    private static func fetchImage(from url: URL?) async -> UIImage? {
        guard let url else { return nil }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let image = UIImage(data: data) else { return nil }
            return image
        } catch {
            return nil
        }
    }

    private static func md5Hex(_ string: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(string.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
