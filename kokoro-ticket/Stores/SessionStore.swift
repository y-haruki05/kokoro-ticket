import Foundation
import Observation

/// 認証セッションの復元・登録・ログイン・ログアウトを画面へ提供するStore
@MainActor
@Observable
final class SessionStore {
    private(set) var session: AuthSession?
    private(set) var currentUser: AuthUser?
    private(set) var isLoading = true
    private(set) var authError: AppError?
    private(set) var registrationMessage: String?
    private(set) var confirmationMessage: String?
    private(set) var resendAvailableAt: Date?
    private(set) var pendingConfirmationEmail: String?

    var isAuthenticated: Bool {
        session != nil
    }

    @ObservationIgnored
    private let repository: any AuthRepository

    @ObservationIgnored
    private var sessionTask: Task<Void, Never>?

    init(
        repository: any AuthRepository,
        isLoading: Bool = true,
        authError: AppError? = nil,
        pendingConfirmationEmail: String? = nil
    ) {
        self.repository = repository
        self.isLoading = isLoading
        self.authError = authError
        self.pendingConfirmationEmail = pendingConfirmationEmail
    }

    /// 保存済みセッションと認証イベント監視を開始し、起動時のログイン状態を確定する
    func restoreSession() async {
        guard sessionTask == nil else { return }

        observeSessionChanges()
        isLoading = true

        do {
            apply(try await repository.restoreSession())
            authError = nil
        } catch {
            apply(nil)
            authError = normalized(error)
        }

        isLoading = false
    }

    /// 入力値を検証してログインし、成功時は現在ユーザーを更新する
    func signIn(email: String, password: String) async {
        guard !isLoading else { return }

        do {
            let normalizedEmail = try validatedEmail(email)
            try AuthenticationValidator.password(password)
            isLoading = true
            let newSession = try await repository.signIn(email: normalizedEmail, password: password)
            try Task.checkCancellation()
            apply(newSession)
            authError = nil
        } catch is CancellationError {
            // 画面を離れた操作のエラーを次の画面に残さない。
        } catch {
            if !Task.isCancelled { authError = normalized(error) }
        }
        isLoading = false
    }

    func signUp(
        email: String,
        password: String,
        passwordConfirmation: String
    ) async {
        guard !isLoading else { return }

        do {
            let normalizedEmail = try validatedEmail(email)
            try AuthenticationValidator.password(password, forRegistration: true)
            guard password == passwordConfirmation else {
                throw AppError.passwordMismatch
            }

            isLoading = true
            let newSession = try await repository.signUp(
                email: normalizedEmail,
                password: password
            )
            try Task.checkCancellation()
            apply(newSession)
            if newSession == nil {
                registrationMessage = "確認メールを送信しました。メール内のリンクから登録を完了してください。"
                pendingConfirmationEmail = normalizedEmail
                resendAvailableAt = .now.addingTimeInterval(60)
            } else {
                registrationMessage = nil
                pendingConfirmationEmail = nil
            }
            authError = nil
        } catch is CancellationError {
            // 画面を離れた操作のエラーを次の画面に残さない。
        } catch {
            if !Task.isCancelled { authError = normalized(error) }
        }
        isLoading = false
    }

    func signOut() async {
        guard !isLoading else { return }

        do {
            isLoading = true
            try await repository.signOut()
            apply(nil)
            authError = nil
        } catch is CancellationError {
            // 画面を離れた操作のエラーを次の画面に残さない。
        } catch {
            if !Task.isCancelled { authError = normalized(error) }
        }
        isLoading = false
    }

    func resendConfirmation() async {
        guard !isLoading, let email = pendingConfirmationEmail,
              resendAvailableAt.map({ $0 <= .now }) ?? true else { return }
        isLoading = true
        authError = nil
        confirmationMessage = nil
        // 失敗時も連続リクエストを防ぐ。サーバー側の制限は日本語エラーで案内する。
        resendAvailableAt = .now.addingTimeInterval(60)
        defer { isLoading = false }
        do {
            try await repository.resendConfirmation(email: email)
            try Task.checkCancellation()
            confirmationMessage = "確認メールの再送を受け付けました。迷惑メールフォルダも確認してください。"
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { authError = normalized(error) }
        }
    }

    func checkConfirmation(showGuidance: Bool = true) async {
        guard !isLoading else { return }
        isLoading = true
        authError = nil
        if showGuidance { confirmationMessage = nil }
        defer { isLoading = false }
        do {
            let restored = try await repository.restoreSession()
            try Task.checkCancellation()
            if let restored {
                apply(restored)
            } else if showGuidance {
                confirmationMessage = "メール内のリンクを開いた後、ログインして認証の完了を確認してください。"
            }
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { authError = normalized(error) }
        }
    }

    func clearError() {
        authError = nil
    }

    func clearRegistrationMessage() {
        registrationMessage = nil
    }

    func clearPendingConfirmation() {
        registrationMessage = nil
        pendingConfirmationEmail = nil
        confirmationMessage = nil
        resendAvailableAt = nil
        authError = nil
    }

    private func observeSessionChanges() {
        let changes = repository.sessionChanges()
        sessionTask = Task { [weak self] in
            for await session in changes {
                guard !Task.isCancelled else { return }
                self?.apply(session)
            }
        }
    }

    deinit { sessionTask?.cancel() }

    private func apply(_ session: AuthSession?) {
        self.session = session
        currentUser = session?.user
        if session != nil { clearPendingConfirmation() }
    }

    private func validatedEmail(_ email: String) throws -> String {
        try EmailAddressValidator.normalized(email)
    }

    private func normalized(_ error: Error) -> AppError {
        if let appError = error as? AppError {
            return appError
        }
        if error is URLError {
            return .authentication(description: "通信できませんでした。インターネット接続を確認して、もう一度お試しください。")
        }
        return .authentication(description: "操作を完了できませんでした。しばらく待ってから、もう一度お試しください。")
    }
}
