import SwiftUI

/// 認証リンクを開いた後、既存のログインによってサーバー側の確認状態を確かめる。
struct EmailConfirmationPendingView: View {
    let email: String
    var store: SessionStore?
    let onReturnToLogin: () -> Void
    @State private var operation: Task<Void, Never>?
    @State private var isResending = false
    @State private var showsLogin = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Image("cat_ticket")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 154, height: 126)
                    .accessibilityHidden(true)
                Text("確認メールを送信しました")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(AppColors.primaryDark)
                    .accessibilityAddTraits(.isHeader)
                Text(email)
                    .font(AppTypography.cardTitle)
                    .foregroundStyle(AppColors.textPrimary)
                    .textSelection(.enabled)
                Text("届いたメールのリンクを開き、メール認証を完了してください。認証後にログインすると、プロフィール設定へ進みます。登録済みの方はそのままホームへ進みます。")
                    .font(AppTypography.body)
                    .foregroundStyle(AppColors.textSecondary)
                if let store {
                    if let error = store.authError {
                        AuthenticationFeedbackView(imageName: "cat_sad", title: "操作を完了できませんでした", message: error.localizedDescription)
                    }
                    if let message = store.confirmationMessage {
                        AuthenticationFeedbackView(imageName: "cat_default", title: "メール認証のご案内", message: message)
                    }
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let remaining = max(0, Int(ceil((store.resendAvailableAt ?? .distantPast).timeIntervalSince(context.date))))
                        PrimaryActionButton(title: "確認メールを再送する", isLoading: isResending && store.isLoading, isDisabled: remaining > 0 || store.isLoading) {
                            perform(resending: true) { await store.resendConfirmation() }
                        }
                        if remaining > 0 {
                            Text("再送はあと\(remaining)秒でできます")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColors.textSecondary)
                        }
                    }
                    Button {
                        perform {
                            await store.checkConfirmation()
                            if !Task.isCancelled && !store.isAuthenticated && store.authError == nil {
                                showsLogin = true
                            }
                        }
                    } label: {
                        HStack {
                            if !isResending && store.isLoading {
                                ProgressView().accessibilityHidden(true)
                            }
                            Text("認証が完了したか確認する")
                        }
                    }
                    .accessibilityLabel(!isResending && store.isLoading ? "認証の完了を確認中" : "認証が完了したか確認する")
                    .buttonStyle(AppSecondaryButtonStyle())
                    .disabled(store.isLoading)
                    Button("メールアドレスを変更する") { store.clearPendingConfirmation() }
                        .frame(minHeight: 44)
                        .disabled(store.isLoading)
                }
                Button("ログイン画面へ進む", action: onReturnToLogin)
                    .frame(minHeight: 44)
                    .disabled(store?.isLoading == true)
                Text("メールが届かない場合は、迷惑メールフォルダや入力したアドレスを確認してください。")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 26)
            .padding(.vertical, 36)
        }
        .background(AppColors.background.ignoresSafeArea())
        .navigationDestination(isPresented: $showsLogin) {
            if let store { LoginView(store: store, initialEmail: email) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, let store { perform { await store.checkConfirmation(showGuidance: false) } }
        }
        .onDisappear { operation?.cancel(); store?.clearError() }
    }

    private func perform(resending: Bool = false, _ action: @escaping @MainActor () async -> Void) {
        guard operation == nil else { return }
        isResending = resending
        operation = Task {
            await action()
            operation = nil
        }
    }
}

#Preview {
    NavigationStack {
        EmailConfirmationPendingView(email: "kokoro@example.com", onReturnToLogin: {})
    }
}
