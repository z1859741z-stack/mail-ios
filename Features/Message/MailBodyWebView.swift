import SwiftUI
import UIKit
import WebKit

/// 邮件正文的 WKWebView（TASK-008）：HTML 渲染 + 统一样式注入。
/// 高度自适应（整页跟外层 ScrollView 一起滚，自身不滚动）；
/// 正文里的链接点开去系统浏览器，不在本页内跳走。
struct MailBodyWebView: UIViewRepresentable {
    /// 处理好的完整 HTML（已替换 cid、升级 https、按设置处理远程图片）。
    var html: String
    @Binding var height: CGFloat

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.dataDetectorTypes = []
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.navigationDelegate = context.coordinator
        context.coordinator.observe(webView: webView, height: $height)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        // 只在 HTML 真变了时重载，免得高度回调触发无效重载循环。
        if context.coordinator.loadedHTML != html {
            context.coordinator.loadedHTML = html
            webView.loadHTMLString(html, baseURL: nil)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loadedHTML: String?
        private var observation: NSKeyValueObservation?
        private var heightBinding: Binding<CGFloat>?

        /// 内容高度变化（图片陆续加载）时同步回 SwiftUI。
        func observe(webView: WKWebView, height: Binding<CGFloat>) {
            heightBinding = height
            observation?.invalidate()
            observation = webView.scrollView.observe(\.contentSize, options: [.new]) { _, change in
                guard let newHeight = change.newValue?.height, newHeight > 0 else { return }
                // KVO 可能不在主线程，高度回写走主线程。
                DispatchQueue.main.async {
                    if abs(newHeight - height.wrappedValue) > 1 {
                        height.wrappedValue = newHeight
                    }
                }
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            // 正文里的链接点开去系统浏览器，不在本页内跳走。
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url,
               url.scheme == "http" || url.scheme == "https" {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}

/// 邮件 HTML 的组装与加工（TASK-008）：统一样式、cid 替换、远程图片。
enum MailHTML {
    /// 把 MessageDetail 变成可直接加载的完整 HTML。
    /// - loadRemoteImages: 设置里的开关；关掉时远程图片不加载，
    ///   只留占位块（防追踪像素）。内嵌图片是本地数据，不受影响。
    static func build(detail: MessageDetail, isDark: Bool, loadRemoteImages: Bool) -> String {
        guard let html = detail.htmlBody, !html.isEmpty else {
            return wrapPlainText(detail.plainText, isDark: isDark)
        }
        var body = replaceCids(in: html, images: detail.inlineImages)
        body = upgradeToHTTPS(body)
        if !loadRemoteImages {
            body = stripRemoteImages(body)
        }
        return wrap(body: body, isDark: isDark)
    }

    /// 纯文本包一层统一样式（阅读模式 / 翻译后显示 / 无 HTML 邮件用）。
    /// v2 稿：正文 15pt、行高 1.7；阅读模式放大到 18pt。
    static func wrapPlainText(_ text: String, isDark: Bool, fontSize: CGFloat = 15) -> String {
        wrap(body: escapeHTML(text).replacingOccurrences(of: "\n", with: "<br>"), isDark: isDark, fontSize: fontSize)
    }

    // MARK: - 加工

    /// `cid:xxx` 换成本地 data URL（内嵌图片数据已在内存里，不发起请求）。
    /// Content-ID 可能带尖括号，HTML 里引用时两种写法都可能出现，都替换。
    private static func replaceCids(in html: String, images: [MessageDetail.InlineImage]) -> String {
        var result = html
        for image in images {
            let dataURL = "data:\(image.mimeType);base64,\(image.data.base64EncodedString())"
            let escaped = NSRegularExpression.escapedPattern(for: image.contentId)
            for pattern in ["cid:\\s*\(escaped)", "cid:\\s*<\(escaped)>"] {
                guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
                let range = NSRange(result.startIndex..., in: result)
                result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: dataURL)
            }
        }
        return result
    }

    /// 远程图片地址 http:// 升成 https://（只动 src 属性，链接 href 不动）。
    private static func upgradeToHTTPS(_ html: String) -> String {
        html
            .replacingOccurrences(of: "src=\"http://", with: "src=\"https://")
            .replacingOccurrences(of: "src='http://", with: "src='https://")
    }

    /// 远程图片关掉时：http(s) 的 <img> 换成占位块，不发起任何请求。
    /// srcset 里混着的远程地址极少见，暂不处理（见汇报）。
    private static func stripRemoteImages(_ html: String) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: "<img[^>]*src=[\"']https?://[^\"']*[\"'][^>]*>",
            options: .caseInsensitive
        ) else { return html }
        let range = NSRange(html.startIndex..., in: html)
        return regex.stringByReplacingMatches(
            in: html, range: range,
            withTemplate: "<div class=\"remote-off\">远程图片已关闭（设置里可打开）</div>"
        )
    }

    private static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// 统一样式：系统字体、正文 15pt、行高 1.7（v2 Detail 稿）；
    /// 左右边距和标题对齐、图片自适应宽度圆角、链接加粗 + 有色下划线
    ///（稿子 --link：浅 #3A3FA8；深色整页 invert 后颜色由滤镜决定，
    /// 尽力而为，真机再看）。
    /// 深色模式：整页 invert + hue-rotate，图片再反一次回来（图片不反）；
    /// 这是尽力而为的做法，个别带底色的邮件可能偏色，真机再看。
    private static func wrap(body: String, isDark: Bool, fontSize: CGFloat = 15) -> String {
        let darkCSS = isDark
            ? """
              html { background: #fff; filter: invert(1) hue-rotate(180deg); }
              img, video, picture, svg { filter: invert(1) hue-rotate(180deg); }
              """
            : ""
        return """
        <!DOCTYPE html>
        <html><head><meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        :root { color-scheme: light dark; }
        body { font-family: -apple-system, sans-serif; font-size: \(Int(fontSize))px; line-height: 1.7;
               color: #17181A; background: transparent; margin: 0; padding: 0;
               overflow-wrap: break-word; word-break: break-word; }
        p { margin: 0 0 14px; }
        a { color: inherit; font-weight: 700; text-decoration: underline;
            text-decoration-color: #3A3FA8; text-underline-offset: 3px; }
        img, video { max-width: 100% !important; height: auto !important; border-radius: 12px; }
        table { max-width: 100% !important; }
        pre { white-space: pre-wrap; overflow-wrap: break-word; }
        blockquote { margin-left: 0; padding-left: 12px; border-left: 2px solid rgba(120,125,135,.3); }
        .remote-off { background: rgba(120,125,135,.15); border-radius: 12px; color: #5E6166;
                      font-size: 14px; text-align: center; padding: 24px 12px; margin: 8px 0; }
        .img-broken { background: rgba(120,125,135,.15); border-radius: 12px; color: #5E6166;
                      font-size: 14px; text-align: center; padding: 24px 12px; margin: 8px 0; }
        \(darkCSS)
        </style></head><body>
        \(body)
        <script>
        // 图片懒加载 + 加载失败显示占位，不留大空白。
        document.querySelectorAll('img').forEach(function(img) {
          img.setAttribute('loading', 'lazy');
          function broken() {
            var d = document.createElement('div');
            d.className = 'img-broken';
            d.textContent = '图片无法加载';
            img.replaceWith(d);
          }
          if (img.complete && img.naturalWidth === 0) { broken(); }
          else { img.addEventListener('error', broken); }
        });
        </script>
        </body></html>
        """
    }
}
