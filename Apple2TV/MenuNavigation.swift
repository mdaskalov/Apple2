import SwiftUI
import UIKit

/// The menu's pages, gone through as in the Settings app: a page opens in
/// place of the one it was chosen on, at the same place; Back goes back to
/// that one, the row it was chosen with focused again.  (Not a
/// `NavigationStack`: in the menu's cover its pages came up empty.)
@MainActor @Observable
final class MenuNavigation {
    struct Page: Identifiable {
        let id = UUID()
        let title: String
        let content: AnyView
        /// The row it was opened with, on the page under it.
        let opener: String
    }

    /// Over the first page, the last one shown.
    private(set) var pages: [Page] = []
    /// The row to focus, on the page gone back to.
    private(set) var returning: String?
    /// What the focused row does, under the badge.
    var help: String?

    func push(_ title: String, from opener: String, content: some View) {
        returning = nil
        pages.append(Page(title: title, content: AnyView(content), opener: opener))
    }

    func pop() {
        returning = pages.popLast()?.opener
    }
}

extension EnvironmentValues {
    /// The menu's focus scope: the rows' default focus is in it.
    @Entry var menuScope: Namespace.ID?
    /// The row only shows something (`MenuInfo`): its text in gray.
    @Entry var menuInfoRow = false
    /// What the row does (`menuHelp`).
    @Entry var menuHelpText: String?
}

/// The focus a row asks for when its page comes up.
private struct MenuFocus: ViewModifier {
    @Environment(\.menuScope) private var scope
    let preferred: Bool

    func body(content: Content) -> some View {
        if let scope {
            content.prefersDefaultFocus(preferred, in: scope)
        } else {
            content
        }
    }
}

extension View {
    /// A page of the menu: `shown`, or under another one – unseen, and its
    /// rows not to be focused.
    func menuPage(shown: Bool) -> some View {
        opacity(shown ? 1 : 0)
            .disabled(!shown)
            .accessibilityHidden(!shown)
    }

    /// Focused when its page comes up if `preferred`.
    func menuFocus(_ preferred: Bool) -> some View {
        modifier(MenuFocus(preferred: preferred))
    }
}

extension View {
    /// What the row does, shown under the badge while it has the focus (as
    /// in the Settings app): `MenuRowStyle` sees to it.  Not with `focused`
    /// around the row: it then didn't get the focus back (`menuFocus`).
    func menuHelp(_ text: String) -> some View {
        environment(\.menuHelpText, text)
    }
}

/// A section with its title in gray, as the menu has them: as its first
/// row (a list's section headers don't show in the menu's cover).
struct MenuSection<Content: View>: View {
    let heading: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        Section {
            MenuHeading(heading)
            content().menuRows()
        }
    }
}

extension View {
    /// The rows in a capsule each, as the Settings app has them: drawn by
    /// the buttons and toggles themselves (`MenuRowStyle`), not the list's
    /// focus effect, which grows the focused row to the right.
    func menuRows() -> some View {
        listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            .buttonStyle(MenuRowStyle())
            .labelStyle(MenuLabelStyle())
            .toggleStyle(MenuToggleStyle())
    }

    /// A row's capsule: a system fill (it suits light and dark), white
    /// with dark text when focused; the same size either way.  `dimmed`
    /// (a row that only shows something, or one disabled): its text gray,
    /// as the headings.
    func menuCapsule(focused: Bool = false, dimmed: Bool = false) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 30)
            .padding(.vertical, 18)
            .foregroundStyle(focused ? AnyShapeStyle(Color.black.opacity(dimmed ? 0.6 : 1))
                : dimmed ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
            .background(MenuCapsuleFill(focused: focused))
    }
}

/// A row's capsule behind it: white when focused; otherwise the system
/// fill in dark mode, a darker gray in light mode (the system fill
/// vanishes over the menu's light material).
private struct MenuCapsuleFill: View {
    @Environment(\.colorScheme) private var scheme
    let focused: Bool

    var body: some View {
        Capsule(style: .continuous)
            .fill(focused ? AnyShapeStyle(Color.white)
                : scheme == .light ? AnyShapeStyle(Color.black.opacity(0.1)) : AnyShapeStyle(.fill.tertiary))
    }
}

/// A menu row: its label in a capsule (`menuCapsule`).
struct MenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        @Environment(\.isFocused) private var focused
        @Environment(\.isEnabled) private var enabled
        @Environment(\.menuInfoRow) private var info
        @Environment(\.menuHelpText) private var help
        @Environment(MenuNavigation.self) private var navigation
        let configuration: Configuration

        var body: some View {
            configuration.label
                .menuCapsule(focused: focused, dimmed: info || !enabled)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .animation(.easeOut(duration: 0.15), value: focused)
                .onChange(of: focused) {
                    guard let help else { return }
                    if focused {
                        navigation.help = help
                    } else if navigation.help == help {
                        navigation.help = nil
                    }
                }
        }
    }
}

/// A row's icon and title: the icons in a column of their own, the
/// default padding between it and the titles.
struct MenuLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 0) {
            configuration.icon
                .frame(width: 44)
                .padding(.trailing)
            configuration.title
        }
    }
}

/// A toggle as a menu row: its title, On or Off on the right.
struct MenuToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack {
                configuration.label
                Spacer()
                Text(configuration.isOn ? "On" : "Off").foregroundStyle(.secondary)
            }
        }
    }
}

/// A row that only shows something, focusable as the others (so it can
/// be scrolled to, and a page with nothing else still has the focus).
struct MenuInfo<Label: View>: View {
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button {} label: { label() }
            .environment(\.menuInfoRow, true)
    }
}

/// A section's title, as a row of its own.
struct MenuHeading: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(.secondary)
            .listRowBackground(Color.clear)
            // in line with the rows' titles
            .listRowInsets(EdgeInsets(top: 20, leading: 30, bottom: 6, trailing: 30))
    }
}

/// A row that opens a page: its title, its value (a setting's), a chevron.
struct MenuLink<Destination: View>: View {
    @Environment(MenuNavigation.self) private var navigation
    let title: String
    var systemImage: String?
    var value: String?
    /// The page's title: `title` when nil.
    var pageTitle: String?
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        Button {
            navigation.push(pageTitle ?? title, from: title, content: destination())
        } label: {
            HStack(spacing: 10) {
                if let systemImage {
                    Label(title, systemImage: systemImage)
                } else {
                    Text(title)
                }
                Spacer()
                if let value {
                    Text(value).foregroundStyle(.secondary).lineLimit(1)
                }
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
        }
        .menuFocus(navigation.returning == title)
    }
}

/// A setting with a few values: a row with the one chosen, opening a page
/// of them all (that one checked); choosing one goes back.
struct ChoiceLink<Value: Hashable>: View {
    let title: String
    var systemImage: String?
    @Binding var selection: Value
    let options: [Value]
    let name: (Value) -> String

    var body: some View {
        MenuLink(title: title, systemImage: systemImage, value: name(selection)) {
            ChoicePage(selection: $selection, options: options, name: name)
        }
    }
}

/// The values of a setting, the one chosen checked and focused.
struct ChoicePage<Value: Hashable>: View {
    @Environment(MenuNavigation.self) private var navigation
    @Binding var selection: Value
    let options: [Value]
    let name: (Value) -> String

    var body: some View {
        List {
            ForEach(options, id: \.self) { option in
                Button {
                    selection = option
                    navigation.pop()
                } label: {
                    HStack {
                        Text(name(option))
                        Spacer()
                        if option == selection {
                            Image(systemName: "checkmark")
                        }
                    }
                }
                .menuFocus(option == selection)
            }
            .menuRows()
        }
    }
}

/// "Type a Line…": a row that opens the keyboard at once (a text field's
/// row takes a second click and draws its own field); Done hands the line
/// to `type`, Back on the keyboard drops it.
struct TypeLineButton: View {
    let type: (String) -> Void
    @State private var editing = false

    var body: some View {
        Button("Type a Line…", systemImage: "character.cursor.ibeam") { editing = true }
            .background(KeyboardField(editing: $editing, done: type).frame(width: 1, height: 1))
    }
}

/// A text field not seen: while `editing` it is first responder, which on
/// tvOS brings up the full-screen keyboard.
private struct KeyboardField: UIViewRepresentable {
    @Binding var editing: Bool
    let done: (String) -> Void

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.alpha = 0.02
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.returnKeyType = .done
        let coordinator = context.coordinator
        field.addTarget(coordinator, action: #selector(Coordinator.committed), for: .primaryActionTriggered)
        field.addTarget(coordinator, action: #selector(Coordinator.committed), for: .editingDidEndOnExit)
        field.addTarget(coordinator, action: #selector(Coordinator.ended), for: .editingDidEnd)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        if editing, !field.isFirstResponder {
            field.text = ""
            context.coordinator.isCommitted = false
            DispatchQueue.main.async { field.becomeFirstResponder() }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    @MainActor final class Coordinator: NSObject {
        var parent: KeyboardField
        var isCommitted = false

        init(parent: KeyboardField) { self.parent = parent }

        /// Done on the keyboard.
        @objc func committed(_ field: UITextField) {
            isCommitted = true
            field.resignFirstResponder()
        }

        /// The keyboard gone, by Done or Back: the line typed after Done.
        @objc func ended(_ field: UITextField) {
            parent.editing = false
            let line = field.text ?? ""
            field.text = ""
            if isCommitted, !line.isEmpty {
                isCommitted = false
                parent.done(line)
            }
        }
    }
}
