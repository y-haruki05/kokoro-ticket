import SwiftUI

struct AuthenticationInputBoundsPreferenceKey: PreferenceKey {
    static var defaultValue: [CGRect] { [] }

    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

/// キーボード回避はScrollViewに任せ、フォーム全体のoffsetやキーボード高のpaddingは加えない。
struct AuthenticationFormScrollView<Content: View>: View {
    static var coordinateSpaceName: String { "authenticationFormScroll" }

    let focusedField: FocusState<AuthenticationInputField?>.Binding
    @ViewBuilder let content: () -> Content

    @State private var position = ScrollPosition(edge: .top)
    @State private var contentOffset: CGFloat = 0
    @State private var offsetBeforeEditing: CGFloat?
    @State private var inputBounds: [CGRect] = []
    @State private var didScrollWhileEditing = false

    var body: some View {
        ScrollView {
            content()
        }
        .accessibilityIdentifier("authenticationFormScroll")
        .defaultScrollAnchor(.top)
        .scrollPosition($position)
        .coordinateSpace(name: Self.coordinateSpaceName)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, newValue in
            contentOffset = newValue
        }
        .onScrollPhaseChange { _, phase in
            if phase == .interacting, offsetBeforeEditing != nil {
                didScrollWhileEditing = true
            }
        }
        .onPreferenceChange(AuthenticationInputBoundsPreferenceKey.self) { inputBounds = $0 }
        .contentShape(Rectangle())
        .simultaneousGesture(
            SpatialTapGesture(coordinateSpace: .named(Self.coordinateSpaceName)).onEnded { event in
                if !inputBounds.contains(where: { $0.contains(event.location) }) {
                    focusedField.wrappedValue = nil
                }
            }
        )
        .onChange(of: focusedField.wrappedValue) { _, newValue in
            if newValue != nil, offsetBeforeEditing == nil {
                offsetBeforeEditing = contentOffset
                didScrollWhileEditing = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
            if let offsetBeforeEditing, !didScrollWhileEditing {
                position.scrollTo(y: offsetBeforeEditing)
            }
            offsetBeforeEditing = nil
            didScrollWhileEditing = false
        }
        .onDisappear { offsetBeforeEditing = nil }
        .scrollDismissesKeyboard(.interactively)
        .background(AppColors.background.ignoresSafeArea())
    }
}
