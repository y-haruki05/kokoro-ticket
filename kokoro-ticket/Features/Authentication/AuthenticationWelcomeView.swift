import SwiftUI

private enum AuthenticationRoute: Hashable {
    case login, register
}

struct AuthenticationWelcomeView: View {
    let store: SessionStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var path: [AuthenticationRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 24) {
                    Image("app_splash_logo")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 240, maxHeight: 180)
                        .accessibilityHidden(true)
                    Text("こころチケット")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(AppColors.primaryDark)
                        .accessibilityAddTraits(.isHeader)
                    Text("大切な人へ、\n気持ちをチケットにして贈ろう。")
                        .font(.system(.body, design: .rounded, weight: .medium))
                        .foregroundStyle(AppColors.textSecondary)
                        .multilineTextAlignment(.center)
                    PrimaryActionButton(title: "はじめての方") { path = [.register] }
                        .accessibilityHint("メールアドレスで新しいアカウントを作成します")
                    Button("アカウントをお持ちの方") { path = [.login] }
                        .buttonStyle(AppSecondaryButtonStyle())
                        .accessibilityHint("登録済みのアカウントでログインします")
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 36)
            }
            .background(AppColors.background.ignoresSafeArea())
            .navigationDestination(for: AuthenticationRoute.self) { route in
                switch route {
                case .login:
                    LoginView(store: store, onRegister: { path = [.register] }, onWelcome: { path = [] })
                case .register:
                    RegisterView(store: store, onLogin: { path = [.login] }, onWelcome: { path = [] })
                }
            }
        }
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
        .onChange(of: path) { _, _ in store.clearError() }
    }
}

#Preview("ウェルカム・大きな文字") {
    AuthenticationWelcomeView(store: SessionStore(repository: InMemoryAuthRepository(), isLoading: false))
        .environment(\.dynamicTypeSize, .accessibility3)
}
