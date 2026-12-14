import SwiftUI

/// 新規登録の入力検証と、確認メール待ち画面への遷移を担当する画面
struct RegisterView: View {
    let store: SessionStore
    var onLogin: (() -> Void)?
    var onWelcome: (() -> Void)?
    @State private var operation: Task<Void, Never>?

    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""
    @State private var passwordConfirmation = ""
    @State private var completedFields: Set<AuthenticationInputField> = []
    @FocusState private var focusedField: AuthenticationInputField?

    var body: some View {
        Group {
            if let pendingEmail = store.pendingConfirmationEmail {
                EmailConfirmationPendingView(email: pendingEmail, store: store) {
                    store.clearPendingConfirmation()
                    if let onLogin { onLogin() } else { dismiss() }
                }
            } else {
                registrationForm
            }
        }
        .onChange(of: passwordConfirmation) { _, _ in store.clearError() }
        .navigationBarBackButtonHidden(store.pendingConfirmationEmail != nil || store.isLoading)
        .onChange(of: focusedField) { previous, _ in
            if let previous { completedFields.insert(previous) }
        }
        .onChange(of: email) { _, _ in store.clearError() }
        .onChange(of: password) { _, _ in store.clearError() }
        .onDisappear { operation?.cancel(); store.clearError() }
    }

    private var registrationForm: some View {
        AuthenticationFormScrollView(focusedField: $focusedField) {
            VStack(spacing: 22) {
                header

                VStack(spacing: 18) {
                    AuthenticationFormField(
                        title: "メールアドレス",
                        placeholder: "example@example.com",
                        text: $email,
                        usesEmailKeyboard: true,
                        textContentType: .emailAddress,
                        focus: .email,
                        focusedField: $focusedField,
                        submitLabel: .next,
                        onSubmit: {
                            focusedField = .password
                        }
                    )

                    Text("パスワードは6文字以上で、先頭と末尾に空白を入れずに設定してください。")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    AuthenticationFormField(
                        title: "パスワード",
                        placeholder: "6文字以上で入力",
                        text: $password,
                        isSecure: true,
                        textContentType: .newPassword,
                        focus: .password,
                        focusedField: $focusedField,
                        submitLabel: .next,
                        onSubmit: {
                            focusedField = .passwordConfirmation
                        }
                    )

                    AuthenticationFormField(
                        title: "パスワード確認",
                        placeholder: "もう一度入力",
                        text: $passwordConfirmation,
                        isSecure: true,
                        textContentType: .newPassword,
                        focus: .passwordConfirmation,
                        focusedField: $focusedField,
                        submitLabel: .go,
                        onSubmit: signUp
                    )
                }
                .disabled(store.isLoading)
                .padding(20)
                .background(AppColors.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 26))
                .overlay {
                    RoundedRectangle(cornerRadius: 26)
                        .stroke(AppColors.border.opacity(0.85), lineWidth: 1)
                }
                .shadow(color: AppColors.shadow, radius: 12, y: 6)

                if completedFields.contains(.email), let emailError {
                    Label(emailError.localizedDescription, systemImage: "exclamationmark.circle")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColors.textPrimary)
                }
                if let error = store.authError {
                    AuthenticationFeedbackView(
                        imageName: "cat_sad",
                        title: "登録内容を確認してね",
                        message: error.localizedDescription,
                        actionTitle: "閉じる",
                        action: store.clearError
                    )
                }

                PrimaryActionButton(
                    title: "新規登録",
                    isLoading: store.isLoading,
                    isDisabled: !canSubmit
                ) {
                    signUp()
                }

                if completedFields.contains(.passwordConfirmation) && password != passwordConfirmation {
                    Label("パスワード確認には同じパスワードを入力してください。", systemImage: "exclamationmark.circle")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColors.textPrimary)
                }
                Button("アカウントをお持ちの方はログイン") {
                    store.clearPendingConfirmation()
                    if let onLogin { onLogin() } else { dismiss() }
                }
                .frame(minHeight: 44)
                if let onWelcome {
                    Button("ウェルカム画面へ戻る", action: onWelcome)
                        .frame(minHeight: 44)
                }

            }
            .disabled(store.isLoading)
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 36)
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var emailError: AppError? {
        do { _ = try EmailAddressValidator.normalized(email); return nil }
        catch { return error as? AppError }
    }

    private var header: some View {
        VStack(spacing: 9) {
            Image("cat_ticket")
                .resizable()
                .scaledToFit()
                .frame(width: 128, height: 102)
                .accessibilityHidden(true)

            Text("はじめまして！")
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(AppColors.primaryDark)

            Text("こころを届ける準備をしよう")
                .font(.system(.body, design: .rounded, weight: .medium))
                .foregroundStyle(AppColors.textSecondary)
        }
    }

    private var canSubmit: Bool {
        AuthenticationValidator.canSubmit(email: email, password: password, confirmation: passwordConfirmation)
    }

    private func signUp() {
        guard operation == nil, !store.isLoading, canSubmit else { return }
        focusedField = nil
        operation = Task {
            await store.signUp(
                email: email,
                password: password,
                passwordConfirmation: passwordConfirmation
            )
            defer { operation = nil }
            if store.pendingConfirmationEmail != nil {
                password = ""
                passwordConfirmation = ""
            }
        }
    }
}

#Preview("新規登録") {
    NavigationStack {
        RegisterView(
            store: SessionStore(
                repository: InMemoryAuthRepository(),
                isLoading: false
            )
        )
    }
}

#Preview("パスワード不一致") {
    NavigationStack {
        RegisterView(
            store: SessionStore(
                repository: InMemoryAuthRepository(),
                isLoading: false,
                authError: .passwordMismatch
            )
        )
    }
}

#Preview("メール確認待ち") {
    NavigationStack {
        RegisterView(
            store: SessionStore(
                repository: InMemoryAuthRepository(
                    signUpRequiresEmailConfirmation: true
                ),
                isLoading: false,
                pendingConfirmationEmail: "kokoro@example.com"
            )
        )
    }
}
