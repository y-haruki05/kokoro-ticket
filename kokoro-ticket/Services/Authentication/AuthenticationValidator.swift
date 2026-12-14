import Foundation

/// パスワードは自動で切り詰めない。既存ユーザーのパスワードをそのまま送信する。
enum AuthenticationValidator {
    static let minimumPasswordLength = 6

    static func password(_ password: String, forRegistration: Bool = false) throws {
        guard !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AppError.passwordRequired
        }
        if forRegistration {
            guard password.count >= minimumPasswordLength else {
                throw AppError.passwordTooShort(minimumLength: minimumPasswordLength)
            }
            guard password == password.trimmingCharacters(in: .whitespacesAndNewlines) else {
                throw AppError.authentication(description: "パスワードの先頭と末尾の空白を取り除いてください。")
            }
        }
    }

    static func canSubmit(email: String, password: String, confirmation: String? = nil) -> Bool {
        do {
            _ = try EmailAddressValidator.normalized(email)
            try self.password(password, forRegistration: confirmation != nil)
            return confirmation.map { $0 == password } ?? true
        } catch {
            return false
        }
    }
}
