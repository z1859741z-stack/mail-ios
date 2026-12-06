import AuthenticationServices
import CryptoKit
import Foundation
import UIKit

/// Outlook OAuth2（Microsoft Entra，Authorization Code + PKCE，公开客户端，无 secret）。
/// Entra 应用注册由 Hark 定：clientId 填进下面的占位符，redirect URI 须在 Entra 应用里
/// 登记为与这里完全一致的值。token 只进 Keychain，绝不进 SwiftData、日志、仓库。
enum OutlookOAuthConfig {
    /// Hark 在 Entra 注册应用后填入（应用的“应用程序(客户端) ID”）。
    /// 空表示未配置：界面会提示，不会发起登录。
    static let clientId = ""

    /// 回调 scheme：须在 project.yml 的 CFBundleURLTypes 里登记，
    /// 也须在 Entra 应用的“重定向 URI”里登记为 `msauth.com.z1859741z.mailapp://auth`。
    static let redirectScheme = "msauth.com.z1859741z.mailapp"
    static var redirectURI: String { "\(redirectScheme)://auth" }

    /// 个人 Outlook（@outlook.com / @hotmail.com）与工作账号都走 common。
    static let tenant = "common"

    /// IMAP / SMTP 各要一个 scope；offline_access 拿 refresh token，
    /// token 过期后不用重新登录就能刷新。
    static let scopes = "https://outlook.office365.com/IMAP.AccessAsUser.All https://outlook.office365.com/SMTP.Send offline_access"

    static var authorizeURL: URL {
        URL(string: "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/authorize")!
    }
    static var tokenURL: URL {
        URL(string: "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/token")!
    }
}

/// 一次 OAuth 换到的 token。refresh token 可能为空时沿用旧的，见 refresh。
struct OutlookTokens: Sendable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
}

enum OutlookOAuthError: Error {
    case notConfigured
    case userCancelled
    case noAuthorizationCode
    case invalidResponse
    case tokenRequestFailed(Int)
    case tokenExpired
}

extension OutlookOAuthError: LocalizedError {
    /// 给界面看的中文。凭据本身绝不出现在这里。
    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Outlook 登录尚未配置：需先在 Microsoft Entra 注册应用并填入 Client ID（见 TASK-006 汇报）"
        case .userCancelled:
            return "已取消 Microsoft 登录"
        case .noAuthorizationCode:
            return "Microsoft 登录未返回授权码，请重试"
        case .invalidResponse:
            return "Microsoft 登录返回异常，请重试"
        case .tokenRequestFailed:
            return "Microsoft 授权失败，请检查网络后重试"
        case .tokenExpired:
            return "Microsoft 登录已过期，请删除账号后重新添加"
        }
    }
}

/// Outlook 登录：打开微软登录页拿授权码，换 token。
/// 只有 authorize 要在主线程（ASWebAuthenticationSession + UIApplication），
/// 换 token / 刷新走 URLSession，不钉主线程。
enum OutlookOAuth {
    /// 当前进行中的登录会话：不留着会被提前释放，回调收不到。
    /// 只在 authorize（@MainActor）里读写。
    @MainActor private static var activeSession: ASWebAuthenticationSession?

    private final class PresentationContextProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first { $0.isKeyWindow } ?? UIWindow()
        }
    }
    @MainActor private static let presentationProvider = PresentationContextProvider()

    /// 走完一次授权码流程，返回 token。未配置（clientId 为空）直接报 notConfigured。
    @MainActor
    static func authorize() async throws -> OutlookTokens {
        guard !OutlookOAuthConfig.clientId.isEmpty else {
            throw OutlookOAuthError.notConfigured
        }
        let verifier = randomPKCEVerifier()
        let state = randomString(length: 32)
        var components = URLComponents(url: OutlookOAuthConfig.authorizeURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: OutlookOAuthConfig.clientId),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: OutlookOAuthConfig.redirectURI),
            URLQueryItem(name: "scope", value: OutlookOAuthConfig.scopes),
            URLQueryItem(name: "code_challenge", value: codeChallenge(for: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
        ]
        let callbackURL = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            let session = ASWebAuthenticationSession(
                url: components.url!,
                callbackURLScheme: OutlookOAuthConfig.redirectScheme
            ) { url, error in
                // 回调不一定在主线程，activeSession 是 @MainActor 的，包进 Task 再碰。
                Task { @MainActor in
                    activeSession = nil
                    if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                        continuation.resume(throwing: OutlookOAuthError.userCancelled)
                    } else if let error {
                        continuation.resume(throwing: error)
                    } else if let url {
                        continuation.resume(returning: url)
                    } else {
                        continuation.resume(throwing: OutlookOAuthError.noAuthorizationCode)
                    }
                }
            }
            session.presentationContextProvider = presentationProvider
            session.prefersEphemeralWebBrowserSession = false
            activeSession = session
            guard session.start() else {
                activeSession = nil
                continuation.resume(throwing: OutlookOAuthError.invalidResponse)
                return
            }
        }
        let items = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let returnedState = items.first(where: { $0.name == "state" })?.value,
           returnedState != state {
            throw OutlookOAuthError.invalidResponse
        }
        guard let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else {
            throw OutlookOAuthError.noAuthorizationCode
        }
        return try await exchangeCode(code, verifier: verifier)
    }

    /// 授权码换 token。
    static func exchangeCode(_ code: String, verifier: String) async throws -> OutlookTokens {
        try await requestToken(parameters: [
            ("grant_type", "authorization_code"),
            ("code", code),
            ("redirect_uri", OutlookOAuthConfig.redirectURI),
            ("code_verifier", verifier),
        ], previousRefreshToken: nil)
    }

    /// refresh token 换新的 access token；微软没给新 refresh token 时沿用旧的。
    static func refresh(refreshToken: String) async throws -> OutlookTokens {
        try await requestToken(parameters: [
            ("grant_type", "refresh_token"),
            ("refresh_token", refreshToken),
            ("scope", OutlookOAuthConfig.scopes),
        ], previousRefreshToken: refreshToken)
    }

    private static func requestToken(
        parameters: [(String, String)],
        previousRefreshToken: String?
    ) async throws -> OutlookTokens {
        var request = URLRequest(url: OutlookOAuthConfig.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var components = URLComponents()
        components.queryItems = [URLQueryItem(name: "client_id", value: OutlookOAuthConfig.clientId)]
            + parameters.map { URLQueryItem(name: $0.0, value: $0.1) }
        request.httpBody = components.percentEncodedQuery?.data(using: .utf8)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw OutlookOAuthError.tokenRequestFailed(-1)
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw OutlookOAuthError.tokenRequestFailed((response as? HTTPURLResponse)?.statusCode ?? -1)
        }
        struct TokenResponse: Decodable {
            var accessToken: String
            var refreshToken: String?
            var expiresIn: Int
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let decoded = try? decoder.decode(TokenResponse.self, from: data),
              !decoded.accessToken.isEmpty else {
            throw OutlookOAuthError.invalidResponse
        }
        // 微软刷新时不一定每次都给新 refresh token，没给就沿用旧的；
        // 首次授权没给 refresh token（理论上不应发生）就当过期处理。
        guard let refreshToken = decoded.refreshToken ?? previousRefreshToken, !refreshToken.isEmpty else {
            throw OutlookOAuthError.tokenExpired
        }
        return OutlookTokens(
            accessToken: decoded.accessToken,
            refreshToken: refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(decoded.expiresIn))
        )
    }

    // MARK: - PKCE

    /// code_verifier：43–128 位 URL 安全随机串。
    private static func randomPKCEVerifier() -> String {
        randomString(length: 64)
    }

    private static func randomString(length: Int) -> String {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return String((0..<length).map { _ in alphabet[Int.random(in: 0..<alphabet.count)] })
    }

    /// code_challenge = base64url(SHA256(verifier))，去 padding。
    private static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Outlook token 的唯一出入口：Keychain 存取 + 过期自动刷新。
/// 用 actor 串行化刷新，避免并发刷新把轮换后的 refresh token 顶掉。
actor OutlookTokenStore {
    static let shared = OutlookTokenStore()
    private init() {}

    /// 有效的 access token：没过期直接用；5 分钟内过期先刷新。
    /// 没有 token 报 tokenExpired；刷新失败原样抛出，
    /// 网络错与授权被收回由调用方的 mapError 分开处理。
    func validAccessToken(accountId: UUID) async throws -> String {
        if let access = try? KeychainStore.fetch(accountId: accountId, kind: .oauthAccessToken),
           let expiryString = try? KeychainStore.fetch(accountId: accountId, kind: .oauthTokenExpiry),
           let expiry = TimeInterval(expiryString),
           !access.isEmpty,
           Date().timeIntervalSince1970 < expiry - 300 {
            return access
        }
        guard let refresh = try? KeychainStore.fetch(accountId: accountId, kind: .oauthRefreshToken),
              !refresh.isEmpty else {
            throw OutlookOAuthError.tokenExpired
        }
        // 刷新失败原样抛出：网络错（-1）与授权错（HTTP 400 invalid_grant 等）
        // 由调用方的 mapError 分开处理，不在这里折成 tokenExpired。
        let tokens = try await OutlookOAuth.refresh(refreshToken: refresh)
        try save(tokens: tokens, accountId: accountId)
        return tokens.accessToken
    }

    func save(tokens: OutlookTokens, accountId: UUID) throws {
        try KeychainStore.save(secret: tokens.accessToken, accountId: accountId, kind: .oauthAccessToken)
        try KeychainStore.save(secret: tokens.refreshToken, accountId: accountId, kind: .oauthRefreshToken)
        try KeychainStore.save(secret: String(tokens.expiresAt.timeIntervalSince1970), accountId: accountId, kind: .oauthTokenExpiry)
    }
}
