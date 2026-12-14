import SwiftUI

/// メールアドレスとパスワードによるログイン入力を提供する画面
struct LoginView: View {
    let store: SessionStore
    var onRegister: (() -> Void)?
    var onWelcome: (() -> Void)?
    var initialEmail = ""
    @State private var operation: Task<Void, Never>?
    @State private var showsPasswordHelp = false

    @State private var email = ""
    @State private var password = ""
    @State private var completedFields: Set<AuthenticationInputField> = []
    @FocusState private var focusedField: AuthenticationInputField?

    var body: some View {
        AuthenticationFormScrollView(focusedField: $focusedField) {
            VStack(spacing: 24) {
                header

                VStack(spacing: 18) {
                    AuthenticationFormField(
                        title: "メールアドレス",
                        placeholder: "example@example.com",
                        text: $email,
                        usesEmailKeyboard: true,
                        textContentType: .username,
                        focus: .email,
                        focusedField: $focusedField,
                        submitLabel: .next,
                        onSubmit: {
                            focusedField = .password
                        }
                    )

                    AuthenticationFormField(
                        title: "パスワード",
                        placeholder: "パスワードを入力",
                        text: $password,
                        isSecure: true,
                        textContentType: .password,
                        focus: .password,
                        focusedField: $focusedField,
                        submitLabel: .go,
                        onSubmit: signIn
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
                        title: "うまくログインできませんでした",
                        message: error.localizedDescription,
                        actionTitle: "閉じる",
                        action: store.clearError
                    )
                }

                PrimaryActionButton(
                    title: "ログイン",
                    isLoading: store.isLoading,
                    isDisabled: !AuthenticationValidator.canSubmit(email: email, password: password)
                ) {
                    signIn()
                }

                Button("パスワードを忘れた方") { showsPasswordHelp = true }
                    .font(AppTypography.body)
                    .frame(minHeight: 44)

                if let onRegister {
                    Button("はじめての方は新規登録", action: onRegister)
                        .frame(minHeight: 44)
                } else {
                    NavigationLink("はじめての方は新規登録") { RegisterView(store: store) }
                        .frame(minHeight: 44)
                }
                if let onWelcome {
                    Button("ウェルカム画面へ戻る", action: onWelcome)
                        .frame(minHeight: 44)
                }

            }
            .disabled(store.isLoading)
            .padding(.horizontal, 22)
            .padding(.top, 28)
            .padding(.bottom, 36)
        }
        .navigationBarBackButtonHidden(store.isLoading)
        .onAppear { if email.isEmpty { email = initialEmail } }
        .onChange(of: focusedField) { previous, _ in
            if let previous { completedFields.insert(previous) }
        }
        .onChange(of: email) { _, _ in store.clearError() }
        .onChange(of: password) { _, _ in store.clearError() }
        .onDisappear { operation?.cancel(); store.clearError() }
        .sheet(isPresented: $showsPasswordHelp) {
            NavigationStack {
                ScrollView {
                    Text("パスワード再設定は現在準備中です。パスワードマネージャーに保存したパスワードがないか確認してください。")
                        .font(AppTypography.body)
                        .padding(24)
                }
                .navigationTitle("パスワードを忘れた方")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("閉じる") { showsPasswordHelp = false } } }
            }
        }
    }

    private var emailError: AppError? {
        do { _ = try EmailAddressValidator.normalized(email); return nil }
        catch { return error as? AppError }
    }

    private var header: some View {
        VStack(spacing: 10) {
            Image("cat_welcome")
                .resizable()
                .scaledToFit()
                .frame(width: 132, height: 108)
                .accessibilityHidden(true)

            Text("おかえりなさい")
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(AppColors.primaryDark)

            Text("こころチケットへログイン")
                .font(.system(.body, design: .rounded, weight: .medium))
                .foregroundStyle(AppColors.textSecondary)
        }
    }

    private func signIn() {
        guard operation == nil, !store.isLoading, AuthenticationValidator.canSubmit(email: email, password: password) else { return }
        focusedField = nil
        operation = Task {
            await store.signIn(email: email, password: password)
            operation = nil
        }
    }
}

#Preview("未ログイン") {
    LoginView(
        store: SessionStore(
            repository: InMemoryAuthRepository(),
            isLoading: false
        )
    )
}

#Preview("入力中") {
    LoginView(
        store: SessionStore(
            repository: InMemoryAuthRepository(),
            isLoading: false
        )
    )
}

#Preview("ログインエラー") {
    LoginView(
        store: SessionStore(
            repository: InMemoryAuthRepository(),
            isLoading: false,
            authError: .authentication(
                description: "メールアドレスまたはパスワードを確認してください。"
            )
        )
    )
}

#Preview("Dark Mode") {
    LoginView(
        store: SessionStore(
            repository: InMemoryAuthRepository(),
            isLoading: false
        )
    )
    .preferredColorScheme(.dark)
}

#Preview("iPhone SE相当", traits: .fixedLayout(width: 375, height: 667)) {
    LoginView(
        store: SessionStore(
            repository: InMemoryAuthRepository(),
            isLoading: false
        )
    )
}
