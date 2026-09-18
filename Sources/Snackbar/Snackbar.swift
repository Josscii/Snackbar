import SwiftUI

#if canImport(UIKit) && canImport(SwiftUIIntrospect)
import SwiftUIIntrospect
#endif

public struct SnackbarItemAction {
    var title: LocalizedStringKey
    var onTap: () -> Void

    public init(title: LocalizedStringKey, onTap: @escaping () -> Void) {
        self.title = title
        self.onTap = onTap
    }
}

public struct SnackbarItem: Equatable {
    var id = UUID().uuidString
    var text: LocalizedStringKey
    var duration: Double
    var showProgress: Bool
    var showCloseButton: Bool
    var action: SnackbarItemAction?

    public static func == (lhs: SnackbarItem, rhs: SnackbarItem) -> Bool {
        lhs.id == rhs.id
    }
}

public class SnackbarState: ObservableObject {
    @Published
    var pendingItems: [SnackbarItem] = []

    public static let shared = SnackbarState()
    public static let sheet = SnackbarState()
    public static let fullScreenCover = SnackbarState()

    public init() {}

    public func show(
        text: LocalizedStringKey,
        duration: Double = 1.5,
        showProgress: Bool = false,
        showCloseButton: Bool = false,
        action: SnackbarItemAction? = nil)
    {
        withAnimation {
            let item = SnackbarItem(text: text, duration: duration, showProgress: showProgress, showCloseButton: showCloseButton, action: action)
            pendingItems = [item]
        }
    }

    public func hide(item: SnackbarItem? = nil) {
        withAnimation {
            if let item {
                pendingItems.removeAll { $0 == item }
            } else {
                pendingItems = []
            }
        }
    }
}

struct Snackbar: View {
    var avoidanceBottomInset: CGFloat = 0

    @EnvironmentObject private var state: SnackbarState

    @Environment(\.colorScheme) var colorScheme

    var foregorundColor: Color {
        colorScheme == .dark ? Color(red: 38/255.0, green: 38/255.0, blue: 38/255.0) : .white
    }

    var backgroundColor: Color {
        colorScheme == .dark ? .white : Color(red: 38/255.0, green: 38/255.0, blue: 38/255.0)
    }

    @State private var childSafeAreaBottomInset: CGFloat = 0

    var body: some View {
        Group {
            if let item = state.pendingItems.first {
                HStack(spacing: 8) {
                    if item.showProgress {
                        ProgressView()
                            .tint(foregorundColor)
                    }

                    Text(item.text)
                        .foregroundStyle(foregorundColor)

                    Spacer()

                    if let action = item.action {
                        Button(action.title) {
                            action.onTap()
                            state.hide(item: item)
                        }
                        .tint(foregorundColor)
                    }

                    if item.showCloseButton {
                        Button {
                            state.hide(item: item)
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .tint(foregorundColor)
                    }
                }
                .padding()
                .frame(maxWidth: 450, alignment: .leading)
                .background(backgroundColor.shadow(.drop(radius: 6)))
                .clipShape(.rect(cornerRadius: 4))
                .padding()
                .safeAreaPadding(.bottom, max(childSafeAreaBottomInset, avoidanceBottomInset))
                .transition(.opacity)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea()
                .onAppear {
                    if item.duration > 0 && !item.showProgress {
                        DispatchQueue.main.asyncAfter(deadline: .now() + item.duration) {
                            state.hide(item: item)
                        }
                    }
                }
                .id(item.id)
            }
        }
#if canImport(UIKit) && canImport(SwiftUIIntrospect)
        .introspect(.viewController, on: .iOS(.v17...)) { viewController in
            DispatchQueue.main.async {
                let contentViewController = viewController.snackbarContentViewController
                guard let bottomInset = contentViewController.viewIfLoaded?.safeAreaInsets.bottom,
                      bottomInset != childSafeAreaBottomInset
                else { return }

                childSafeAreaBottomInset = bottomInset
            }
        }
#endif
    }
}

#if canImport(UIKit) && canImport(SwiftUIIntrospect)
private extension UIViewController {
    var snackbarContentViewController: UIViewController {
        let child: UIViewController?
        if let tabBarController = self as? UITabBarController {
            child = tabBarController.selectedViewController
        } else if let navigationController = self as? UINavigationController {
            let visible = navigationController.visibleViewController
            child = visible?.parent === navigationController ? visible : navigationController.topViewController
        } else {
            child = children.first { $0.hasVisibleSnackbarContent }
        }

        guard let child, child.hasVisibleSnackbarContent else { return self }
        return child.snackbarContentViewController
    }

    var hasVisibleSnackbarContent: Bool {
        guard let view = viewIfLoaded else { return false }
        return view.window != nil && !view.isHidden && view.alpha > 0 && !view.bounds.isEmpty
    }
}
#endif

private struct SnackbarAvoidancePreferenceKey: PreferenceKey {
    static var defaultValue: [Anchor<CGRect>] { [] }

    static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
        value.append(contentsOf: nextValue())
    }
}

public struct UseSnackbar: ViewModifier {
    public func body(content: Content) -> some View {
        content
            .overlayPreferenceValue(SnackbarAvoidancePreferenceKey.self) { anchors in
                GeometryReader { proxy in
                    let bottomInset = anchors.reduce(CGFloat.zero) { inset, anchor in
                        let frame = proxy[anchor]
                        guard frame.height > 0 else { return inset }
                        return max(inset, proxy.size.height - frame.minY)
                    }

                    Snackbar(avoidanceBottomInset: bottomInset)
                }
                .ignoresSafeArea()
            }
    }
}

public extension View {
    func snackbarAvoidanceArea(isEnabled: Bool = true) -> some View {
        anchorPreference(key: SnackbarAvoidancePreferenceKey.self, value: .bounds) { isEnabled ? [$0] : [] }
    }

    func useSnackbar(_ state: SnackbarState = SnackbarState.shared) -> some View {
        modifier(UseSnackbar())
            .environmentObject(state)
    }

    func sheetWithSnackbar<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content()
                .useSnackbar(.sheet)
        }
    }

    func sheetWithSnackbar<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        sheet(item: item, onDismiss: onDismiss) {
            content($0)
                .useSnackbar(.sheet)
        }
    }

    func fullScreenCoverWithSnackbar<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        fullScreenCover(isPresented: isPresented, onDismiss: onDismiss) {
            content()
                .useSnackbar(.fullScreenCover)
        }
    }

    func fullScreenCoverWithSnackbar<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        fullScreenCover(item: item, onDismiss: onDismiss) {
            content($0)
                .useSnackbar(.fullScreenCover)
        }
    }
}
