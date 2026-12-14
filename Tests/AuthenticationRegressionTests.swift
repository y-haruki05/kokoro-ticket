import Foundation

// 既存プロジェクトにテストターゲットがないため、実際のStoreとModelを直接コンパイルして実行する。
@MainActor
private final class RecordingAuthRepository: AuthRepository {
    var restored: AuthSession?
    var signupResult: AuthSession?
    var error: Error?
    var delay: Duration = .zero
    var signupCalls = 0
    var signinCalls = 0
    var resendCalls = 0
    var lastEmail: String?
    var lastPassword: String?
    var continuation: AsyncStream<AuthSession?>.Continuation?

    func signUp(email: String, password: String) async throws -> AuthSession? {
        signupCalls += 1
        lastEmail = email
        lastPassword = password
        try await Task.sleep(for: delay)
        if let error { throw error }
        return signupResult
    }
    func signIn(email: String, password: String) async throws -> AuthSession {
        signinCalls += 1
        lastEmail = email
        lastPassword = password
        try await Task.sleep(for: delay)
        if let error { throw error }
        return Self.session
    }
    func resendConfirmation(email: String) async throws {
        resendCalls += 1
        try await Task.sleep(for: delay)
        if let error { throw error }
    }
    func signOut() async throws { restored = nil }
    func currentUser() async throws -> AuthUser? { restored?.user }
    func restoreSession() async throws -> AuthSession? {
        if let error { throw error }
        return restored
    }
    func sessionChanges() -> AsyncStream<AuthSession?> {
        AsyncStream { continuation = $0 }
    }
    static var session: AuthSession {
        AuthSession(user: AuthUser(id: UUID(), email: "test@example.com"), expiresAt: .now.addingTimeInterval(3600))
    }
}

@main
@MainActor
struct AuthenticationRegressionTests {
    static var checks = 0
    static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        guard condition() else { fatalError("FAIL: \(message)") }
    }

    static func main() async throws {
        let normalizedEmail = try EmailAddressValidator.normalized(" test@example.com \n")
        expect(normalizedEmail == "test@example.com", "メール前後の空白を除去")
        for email in ["", "abc", "a@@example.com", "a@.com", "a@b.", "a b@example.com", "a\u{200B}@example.com", "a@b..com", ".a@example.com", "a.@example.com", "a@-example.com", "a@exam_ple.com"] {
            expect(!AuthenticationValidator.canSubmit(email: email, password: "123456"), "不正メールの送信を防止")
        }
        expect(!AuthenticationValidator.canSubmit(email: "a@b.com", password: ""), "パスワード必須")
        expect(!AuthenticationValidator.canSubmit(email: "a@b.com", password: "      "), "空白のみの入力")
        expect(!AuthenticationValidator.canSubmit(email: "a@b.com", password: "12345", confirmation: "12345"), "登録時6文字未満を拒否")
        expect(!AuthenticationValidator.canSubmit(email: "a@b.com", password: "123456", confirmation: "654321"), "不一致を拒否")
        expect(!AuthenticationValidator.canSubmit(email: "a@b.com", password: " 123456", confirmation: " 123456"), "登録時端の空白を拒否")
        expect(AuthenticationValidator.canSubmit(email: "a@b.com", password: "short"), "既存ユーザーの短いパスワードでログイン可能")
        expect(AuthenticationValidator.canSubmit(email: "a@b.com", password: " password "), "既存のパスワードを変更しない")

        let repo = RecordingAuthRepository()
        let store = SessionStore(repository: repo, isLoading: false)
        await store.signUp(email: "invalid", password: "123456", passwordConfirmation: "123456")
        expect(repo.signupCalls == 0 && store.authError == .invalidEmail, "Storeでも不正メールを拒否")
        await store.signUp(email: "test@example.com", password: "123456", passwordConfirmation: "654321")
        expect(repo.signupCalls == 0 && store.authError == .passwordMismatch, "Storeでも不一致を拒否")
        await store.signUp(email: " test@example.com ", password: "123456", passwordConfirmation: "123456")
        expect(store.pendingConfirmationEmail == "test@example.com" && !store.isAuthenticated, "セッションなしの登録は確認待ち")
        expect(store.resendAvailableAt != nil && store.authError == nil, "登録後に再送待ち時間を設定し古いエラーを消す")
        await store.resendConfirmation()
        expect(repo.resendCalls == 0, "登録直後の再送を防止")
        await store.checkConfirmation(showGuidance: false)
        expect(store.confirmationMessage == nil, "復帰時の自動確認では不要な案内を増やさない")
        await store.checkConfirmation()
        expect(store.confirmationMessage != nil && !store.isAuthenticated, "セッションなしならログインを案内")
        store.clearPendingConfirmation()
        expect(store.pendingConfirmationEmail == nil && store.confirmationMessage == nil, "メール変更時に状態をリセット")

        let pending = SessionStore(repository: repo, isLoading: false, pendingConfirmationEmail: "test@example.com")
        await pending.resendConfirmation()
        await pending.resendConfirmation()
        expect(repo.resendCalls == 1 && pending.confirmationMessage != nil, "再送成功と連打防止")

        repo.error = URLError(.notConnectedToInternet)
        let failed = SessionStore(repository: repo, isLoading: false, pendingConfirmationEmail: "test@example.com")
        await failed.resendConfirmation()
        expect(failed.authError?.localizedDescription.contains("接続") == true && !failed.isLoading, "再送失敗は日本語で再試行可能")
        repo.error = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "sensitive server message"])
        await store.signIn(email: "test@example.com", password: "123456")
        expect(store.authError?.localizedDescription.contains("sensitive") == false, "未知のエラー本文を漏らさない")
        expect(store.authError?.localizedDescription.contains("もう一度") == true, "次の操作を日本語で案内")
        repo.error = nil
        repo.delay = .milliseconds(100)
        let first = Task { await store.signIn(email: "test@example.com", password: " password ") }
        while !store.isLoading { await Task.yield() }
        let before = repo.signinCalls
        await store.signIn(email: "test@example.com", password: "123456")
        expect(repo.signinCalls == before, "ログイン二重送信を防止")
        await first.value
        expect(store.isAuthenticated && !store.isLoading, "既存ユーザーはログイン成功")
        expect(repo.lastPassword == " password ", "ログインパスワードをそのまま送信")

        let canceled = SessionStore(repository: repo, isLoading: false)
        let task = Task { await canceled.signIn(email: "test@example.com", password: "123456") }
        while !canceled.isLoading { await Task.yield() }
        task.cancel()
        await task.value
        expect(!canceled.isLoading && canceled.authError == nil && !canceled.isAuthenticated, "画面破棄によるキャンセル")

        repo.restored = RecordingAuthRepository.session
        let restored = SessionStore(repository: repo)
        expect(restored.isLoading, "初期セッション復元中")
        await restored.restoreSession()
        expect(restored.isAuthenticated && !restored.isLoading, "既存セッションを復元")
        let confirmation = SessionStore(repository: repo, isLoading: false, pendingConfirmationEmail: "test@example.com")
        await confirmation.checkConfirmation()
        expect(confirmation.isAuthenticated && confirmation.pendingConfirmationEmail == nil, "セッション更新で確認待ちを終了")
        repo.continuation?.yield(nil)
        for _ in 0..<50 {
            if !restored.isAuthenticated { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        expect(!restored.isAuthenticated, "ログアウトイベントを反映")

        repo.delay = .zero
        repo.signupResult = RecordingAuthRepository.session
        let immediate = SessionStore(repository: repo, isLoading: false)
        await immediate.signUp(email: "test@example.com", password: "123456", passwordConfirmation: "123456")
        expect(immediate.isAuthenticated && immediate.pendingConfirmationEmail == nil, "メール確認無効環境でもセッションを維持")
        print("PASS: \(checks) authentication regression checks")
    }
}
