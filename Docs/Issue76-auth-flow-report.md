# Issue #76 認証フロー改善の実装報告

## Git・変更範囲

- 作業ブランチ: `feature/76/auth-flow-improvement`
- ベース: 最新の `develop` / `origin/develop`、`0136f2f`
- 開始時のブランチ: `feature/72-tutorial-guide`。未コミット変更・未追跡ファイルなし。
- Issue #76はOPEN、本文なし。ユーザーから貼り付けられた詳細要件に従って実装。
- ユーザーの許可に基づきIssue #76としてコミット・Pushし、develop向けPRを作成する。UI最終確認はユーザーが実機で実施する。Issue #77には着手していない。
- 認証画面・共通認証部品・認証Repository/Store・検証コード・本報告のみ変更。
- Migration、RLS、DB、Supabase URL/キー、Bundle Identifier、Signing、Git設定、認証以外の画面仕様は変更なし。
- 新しい外部ライブラリは追加していない。

## 調査結果

既存の `AuthenticationRootView` → `SessionStore` → `AuthRepository` / `SupabaseAuthRepository` を拡張した。Supabase Swift SDKは解決済みの2.49.0を使用する。既存の `AuthUser` / `AuthSession` を維持し、認証後のプロフィール読み込みとプロフィール未設定時の `ProfileSetupView` 分岐は変更していない。

スプラッシュには最低表示時間・セッション復元・プロフィール読み込み完了の判定がある。初回チュートリアルの完了状態も既存の処理を維持した。ログイン済みユーザーのホームへの遷移も維持した。

メール確認待ち画面と登録時のセッションなしレスポンスの処理は既存実装に存在した。確認メール再送、認証用のURL scheme / Universal Link / `onOpenURL`、パスワード再設定は未実装だった。通知のアプリ内Deep Linkは認証用URLとは別の仕組みで、変更していない。Dashboardのメール確認設定・Site URL・Redirect URLs・メール配送設定はこの作業では確認・変更していない。

認証関連PreviewとDEBUG用の画面検証入口がある。Xcodeプロジェクトにアプリのテストターゲットはないため、Foundation/Observationで動く実際の認証コードを直接コンパイルする回帰テストを追加した。

利用規約・プライバシーポリシーはプロフィール画面に公開前の案内があるが、登録時の同意・正式な本文やURLは未実装。今回URLや本文は作成していない。

## 画面とフロー

- 新規追加: ウェルカム画面。既存ロゴ、色、共通ボタン、角丸、フォントを使用。
- ログイン: 「おかえりなさい」、メール・パスワード、表示切替、新規登録・ウェルカムへの導線、パスワードを忘れた方向けの案内。
- 新規登録: メール・パスワード・確認のみ。6文字以上・端の空白を含めない条件を入力前に表示。ログイン・ウェルカムへ戻れる。
- 確認メール: 送信先、認証後の説明、再送、認証確認、メール変更、ログインへの導線。

メール確認が有効な場合:

`ウェルカム → 新規登録 → 確認メール → メール内リンク → 認証確認ボタン → パスワードを再入力してログイン → プロフィール設定 → ホーム`

登録済みでプロフィール設定済みのユーザーはログイン後にホームへ進む。メール確認無効の環境でSupabaseがセッションを返した場合は、そのセッションを維持してプロフィール判定へ進む。メールが実際に送られていない状態で確認待ちを強制しない。

セッションの復元・認証イベントでセッションを取得した場合は自動でプロフィール判定へ進む。アプリ復帰時にもセッションを確認する。ブラウザでメール認証が完了しても、アプリにセッションがない場合は自動判定できないため、ログインによってSupabase側の認証状態を確認する。登録時のパスワードは確認画面へ渡さず、登録後に入力状態から消去する。

再送はSupabaseの `auth.resend(email:type: .signup)` を使用する。再送中・受付完了・失敗を表示し、初回登録直後と各再送操作の後に60秒の待ち時間を表示する。失敗後も連打を防止し、サーバー側の回数制限は日本語で案内する。

## 入力・失敗・操作状態

- メール前後の空白を除去。全角互換文字を正規化。
- 必須項目、メール形式、空白・制御文字、ドットの連続、不正なドメインを検証。
- 登録パスワードは6文字以上、先頭・末尾の空白なし、確認と一致。
- ログインでは既存ユーザーのパスワードを切り詰めたり、新規登録条件を適用したりしない。
- 不正入力時は送信ボタンとReturn送信を抑止。メール形式と確認不一致は対象の入力欄から離れた後に表示。
- UIとStoreの両方で二重送信を防止。通信中は入力と遷移操作を無効化。
- ログイン・登録・再送・認証確認のTaskを画面離脱時にキャンセル。キャンセルはエラー表示しない。
- 入力修正・画面切替で古いエラーを消去。未知のエラー本文を直接ユーザーへ表示しない。
- セッション監視は弱参照を使用し、Store破棄時に停止する。

日本語で案内するエラー:

入力不足、メール形式、パスワード文字数・条件、不一致、認証情報不一致、メール未認証、通信失敗、操作回数制限、確認メール配送失敗、登録機能停止、その他の失敗。既登録メールのエラーはアカウントの存在を断定せず、登録済みの場合のログインを案内する。

認証ログはエラー型・コードのみ。エラー本文、メールアドレス、パスワード、トークン、APIキー、セッション情報を新しいログへ出力しない。

## Accessibility

- 共通入力欄にラベル、ウェルカムの選択ボタンに操作ヒント。
- パスワード表示切替を44ptに拡大。その他の主要操作も44pt以上。
- パスワードは標準のSecureField。表示を明示的に選んだ場合のみTextFieldを使用し、部品離脱時に表示状態を解除。
- ログインのメール欄は `.username`、登録は `.emailAddress`、パスワードは `.password` / `.newPassword`。
- メール用キーボード、自動大文字・自動修正OFF、Returnによる移動・送信、キーボードを閉じる操作。
- 各画面はScrollView、文字はDynamic Type対応のフォント。エラーは文字と記号を使用。
- 通信中のVoiceOverラベル、エラー/再送結果のフィードバックへのAccessibilityフォーカス。
- スプラッシュ・初回チュートリアル表示中は背後の画面の操作・Accessibility要素を抑止。
- 認証画面のボタンアニメーションはReduce Motion時に無効化。
- 確認メール画面の白固定背景を既存のLight/Dark対応色に変更。

## 検証

- Debug: Simulator向け、署名なしでビルド成功。
- Release: Simulator向け、署名なしでビルド成功。
- 新規コンパイラ警告: なし。最終ビルドログの `warning:` / `error:` は0件。
- 回帰テスト: `sh Tests/run-authentication-tests.sh`、41項目成功。
- テストは入力検証、既存パスワード維持、登録後分岐、再送制限・成功・失敗、セッション復元・イベント、二重送信、キャンセル、日本語エラー・未知エラー非公開、復帰時の状態を検証。
- `git diff --check`: 成功。
- 変更ファイルの確認・秘密情報パターン走査: 指摘なし。
- Migration/RLS/設定/プロジェクト構成の差分: なし。
- iPhone SE（第3世代、iOS 18.2）のSimulatorでウェルカム・ログイン・確認メールの表示を確認。通常サイズのウェルカムでは両方のボタンが画面内に収まる。
- 新規登録は最大のAccessibility文字サイズ・Dark Modeで折り返し表示を確認。
- 当初のSimulator確認は画面Previewの起動とスクリーンショットによる表示確認。再レビュー時のUIテスト結果は次項に記載。VoiceOverの実操作は未確認。

ログ・画像は `/private/tmp/kokoro-auth76-*.log` / `/private/tmp/kokoro-auth76-*.png` に保存。ビルド成果物・画像・秘密情報はリポジトリへ追加していない。

## パスワード再設定・公開前の残作業

パスワード再設定は実装を保留した。ログイン画面からは、再設定が現在準備中であることと保存済みパスワードの確認方法を案内する。再設定メール送信やパスワード更新は行わない。

既存コードに認証用コールバックURLがなく、Dashboard側のRedirect設定も確認できないため、推測したURLへ再設定メールを送る実装は追加していない。再設定を完成させるには次が必要:

1. 管理者が実際に使用する認証コールバックURLと、その受信方法（URL schemeまたはUniversal Link）を決定する。
2. Supabase DashboardのAuth URL Configurationに、その承認済みURLをRedirect URLsとして登録する。メール内リンクから正しくアプリへ戻るために必要。Site URLとメールテンプレートも実際の戻り先に合わせて確認する。
3. アプリで回復イベントを通常ログインと区別し、回復用セッションで新しいパスワードを更新する画面を実装する。期限切れ・無効リンク・キャンセルも確認する。
4. 実際のメール配送で確認リンクと回復リンクを検証する。

その他の公開前作業・未確認事項:

- 正式な利用規約・プライバシーポリシーとURL、必要な同意導線の確定。
- Supabaseのメール確認ON、パスワードポリシー、送信制限、SMTP/メール配送設定の確認。コード上の最低文字数は既存の6文字を維持。
- 実際のアカウントで新規登録・既存ユーザーログイン・未認証ログイン・確認メール再送・メール変更・認証後のプロフィール分岐を確認。
- 現在のSupabaseプロジェクトの稼働状態は未確認。停止している場合は管理側で復旧し、コードで回避しない。
- VoiceOver読み上げ・フォーカス・パスワード保護、Reduce Motion、文字拡大時のスクロール操作、キーボード表示中の主要操作を実機で確認。
- 配布用の実機Releaseビルド・Archive・署名は今回のSimulatorビルドとは別途確認。

## 変更ファイル

- `kokoro-ticket/Features/Authentication/AuthenticationWelcomeView.swift`（追加）
- `kokoro-ticket/Features/Authentication/AuthenticationRootView.swift`
- `kokoro-ticket/Features/Authentication/LoginView.swift`
- `kokoro-ticket/Features/Authentication/RegisterView.swift`
- `kokoro-ticket/Features/Authentication/EmailConfirmationPendingView.swift`
- `kokoro-ticket/Features/Authentication/AuthenticationVerificationRootView.swift`
- `kokoro-ticket/Components/AuthenticationFormScrollView.swift`（追加）
- `kokoro-ticket/Components/AuthenticationFormField.swift`
- `kokoro-ticket/Components/AuthenticationFeedbackView.swift`
- `kokoro-ticket/Services/Authentication/AuthenticationValidator.swift`（追加）
- `kokoro-ticket/Services/Authentication/EmailAddressValidator.swift`
- `kokoro-ticket/Stores/SessionStore.swift`
- `kokoro-ticket/Repositories/AuthRepository.swift`
- `kokoro-ticket/Repositories/SupabaseAuthRepository.swift`
- `kokoro-ticket/Repositories/InMemoryAuthRepository.swift`
- `kokoro-ticket/Models/AppError.swift`
- `Tests/AuthenticationRegressionTests.swift`（追加）
- `Tests/run-authentication-tests.sh`（追加）
- `Tests/AuthenticationKeyboardUITests.swift`（追加）
- `Tests/run-authentication-ui-tests.py`（追加）
- `Docs/Issue76-auth-flow-report.md`（追加、本報告）

## 2026年12月14日 再レビュー

- 変更済みファイルと未追跡ファイルをレビュー。MainTabViewのコメント差分とproject.pbxprojの並び替え差分は認証改善と無関係なため元に戻した。
- 最終変更対象21ファイルの秘密情報パターン走査で指摘なし。ローカル認証設定がGit除外対象であることを確認。Migration・RLS・DBモデル・認証設定の変更なし。
- Debug / Release: generic iOS Simulator、署名なしビルドに両方成功。各ログの `warning:` / `error:` は0件。
- `sh Tests/run-authentication-tests.sh`: 41項目成功。
- iPhone SE（第3世代、iOS 18.2）のUIテストは5件中1件成功・4件失敗。最初の4件はキーボードのframeが画面外となり可視性アサーションに失敗。Simulatorアプリを開いた後の新規登録テストは、各入力欄・背景タップでのキーボード消去・登録・確認待ち・メール変更まで成功。
- 初回UIテストの残る4件の成功は未確認。ユーザーの最新指示に従い、スクリーンショット撮影やSimulator UIテストの再実行は行わず、UI最終確認はユーザーが実機で実施する。コードレビュー、Debug・Releaseビルド、認証回帰テストを根拠としてコミット・Push・PR作成を進める。
- ログ: `/private/tmp/kokoro-auth76-review-debug.log`、`/private/tmp/kokoro-auth76-review-release.log`、`/private/tmp/kokoro-auth76-review-ui.log`。UI結果: `/private/tmp/kokoro-auth76-review-ui/results.xcresult`。
