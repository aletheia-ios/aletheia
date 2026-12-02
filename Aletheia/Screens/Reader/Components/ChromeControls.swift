//
//  ChromeControls.swift
//  Aletheia
//
//  Created by Angelo Carasig on 31/8/2026.
//

import SwiftUI

extension Glass {
    static func chrome(tint: Double) -> Glass {
        .clear.tint(.black.opacity(tint)).interactive()
    }
}

extension View {
    func chromeTappable(
        _ feedback: SensoryFeedback = .impact(weight: .light),
        action: @escaping () -> Void
    ) -> some View {
        modifier(ChromeTap(feedback: feedback, action: action))
    }
}

private struct ChromeTap: ViewModifier {
    let feedback: SensoryFeedback
    let action: () -> Void

    @State private var taps = 0

    func body(content: Content) -> some View {
        content
            .tappable {
                taps += 1
                action()
            }
            .sensoryFeedback(feedback, trigger: taps)
    }
}

struct ChromeIcon: View {
    let name: String

    @Environment(\.dimensions) private var dimensions

    init(_ name: String) {
        self.name = name
    }

    var body: some View {
        Image(systemName: name)
            .font(.system(size: dimensions.size.icon16, weight: .semibold))
    }
}

struct ChromeCircular: View {
    let name: String
    let tint: Double
    let label: LocalizedStringKey
    let action: () -> Void

    @Environment(\.dimensions) private var dimensions

    init(_ name: String, tint: Double, label: LocalizedStringKey, action: @escaping () -> Void) {
        self.name = name
        self.tint = tint
        self.label = label
        self.action = action
    }

    var body: some View {
        ChromeIcon(name)
            .frame(width: dimensions.size.control, height: dimensions.size.control)
            .glassEffect(.chrome(tint: tint), in: .circle)
            .contentShape(.circle)
            .chromeTappable(action: action)
            .accessibilityLabel(label)
    }
}

struct ChromeMenu: View {
    let label: LocalizedStringResource
    let value: String
    let symbol: String
    let menu: UIMenu

    @Environment(\.dimensions) private var dimensions

    init(_ label: LocalizedStringResource, value: String, symbol: String, menu: UIMenu) {
        self.label = label
        self.value = value
        self.symbol = symbol
        self.menu = menu
    }

    var body: some View {
        ChromeMenuButton(
            label: String(localized: label),
            value: value,
            symbol: symbol,
            pointSize: dimensions.size.icon16,
            menu: menu
        )
    }
}

extension UIMenu {
    static func picker<Option: Equatable>(
        _ options: [Option],
        selection: Binding<Option>,
        title: (Option) -> String,
        image: (Option) -> String
    ) -> UIMenu {
        UIMenu(
            options: .singleSelection,
            children: options.map { option in
                UIAction(
                    title: title(option),
                    image: UIImage(systemName: image(option)),
                    state: option == selection.wrappedValue ? .on : .off
                ) { _ in
                    guard option != selection.wrappedValue else { return }
                    selection.wrappedValue = option
                }
            })
    }
}

extension UIAction {
    static func toggle(_ title: LocalizedStringResource, isOn: Binding<Bool>) -> UIAction {
        UIAction(
            title: String(localized: title),
            state: isOn.wrappedValue ? .on : .off
        ) { _ in
            isOn.wrappedValue = !isOn.wrappedValue
        }
    }
}

private final class ChromeMenuControl: UIButton {
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let radius = min(bounds.width, bounds.height) / 2
        let dx = point.x - bounds.midX
        let dy = point.y - bounds.midY
        return dx * dx + dy * dy <= radius * radius
    }
}

private struct ChromeMenuButton: UIViewRepresentable {
    let label: String
    let value: String
    let symbol: String
    let pointSize: CGFloat
    let menu: UIMenu

    func makeUIView(context: Context) -> UIButton {
        let button = ChromeMenuControl(configuration: .plain(), primaryAction: nil)
        button.showsMenuAsPrimaryAction = true
        button.tintAdjustmentMode = .normal
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: symbol)
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(
            pointSize: pointSize, weight: .semibold, scale: .medium)
        configuration.baseForegroundColor = .white
        configuration.imageColorTransformer = UIConfigurationColorTransformer { _ in .white }
        configuration.contentInsets = .zero
        button.configuration = configuration
        button.menu = menu
        button.accessibilityLabel = label
        button.accessibilityValue = value
        button.accessibilityHint = String(localized: "Shows a menu")
        button.isEnabled = context.environment.isEnabled
    }
}

struct ChromeAction: View {
    let name: String
    let label: LocalizedStringKey
    let feedback: SensoryFeedback
    let action: () -> Void

    @Environment(\.dimensions) private var dimensions

    init(
        _ name: String,
        label: LocalizedStringKey,
        feedback: SensoryFeedback = .impact(weight: .light),
        action: @escaping () -> Void
    ) {
        self.name = name
        self.label = label
        self.feedback = feedback
        self.action = action
    }

    var body: some View {
        ChromeIcon(name)
            .frame(width: dimensions.size.icon40, height: dimensions.size.icon40)
            .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
            .contentShape(.circle)
            .chromeTappable(feedback, action: action)
            .accessibilityLabel(label)
    }
}

enum ChromeMetrics {
    static let disabledOpacity: Double = 0.35
    static let placeholderFill: Double = 0.12
    static let placeholderWidth: CGFloat = 84
    static let placeholderHeight: CGFloat = 12
    static let track: CGFloat = 6
}

struct ChromeSatellite: View {
    let name: String
    let label: LocalizedStringKey
    let tint: Double
    let action: () -> Void

    @Environment(\.dimensions) private var dimensions

    init(_ name: String, label: LocalizedStringKey, tint: Double, action: @escaping () -> Void) {
        self.name = name
        self.label = label
        self.tint = tint
        self.action = action
    }

    var body: some View {
        GlassEffectContainer {
            ChromeIcon(name)
                .frame(width: dimensions.size.icon40, height: dimensions.size.icon40)
                .glassEffect(.chrome(tint: tint), in: .circle)
                .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
                .contentShape(.circle)
                .chromeTappable(action: action)
                .accessibilityLabel(label)
        }
    }
}

struct ChromeSatellites: View {
    let tint: Double
    let onInfo: () -> Void
    let onComments: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            ChromeSatellite("info", label: "Series info", tint: tint, action: onInfo)
            Spacer(minLength: 0)
            ChromeSatellite("bubble", label: "Comments", tint: tint, action: onComments)
        }
    }
}

struct ChromeStep: View {
    let name: String
    let label: LocalizedStringKey
    let enabled: Bool
    let action: () -> Void

    @Environment(\.dimensions) private var dimensions

    init(
        _ name: String,
        label: LocalizedStringKey,
        enabled: Bool,
        action: @escaping () -> Void
    ) {
        self.name = name
        self.label = label
        self.enabled = enabled
        self.action = action
    }

    var body: some View {
        ChromeIcon(name)
            .frame(width: dimensions.size.icon32, height: dimensions.size.icon32)
            .frame(width: dimensions.touchTarget, height: dimensions.touchTarget)
            .contentShape(.circle)
            .chromeTappable(action: action)
            .accessibilityLabel(label)
            .disabled(!enabled)
            .opacity(enabled ? 1 : ChromeMetrics.disabledOpacity)
    }
}

struct ChromePlaceholder: View {
    let width: CGFloat?
    let height: CGFloat

    init(
        width: CGFloat? = ChromeMetrics.placeholderWidth,
        height: CGFloat = ChromeMetrics.placeholderHeight
    ) {
        self.width = width
        self.height = height
    }

    var body: some View {
        Capsule()
            .fill(.white.opacity(ChromeMetrics.placeholderFill))
            .frame(width: width, height: height)
            .shimmer()
    }
}

struct ChromePanel<Seek: View, Bottom: View>: View {
    let tint: Double
    let seek: Seek
    let bottom: Bottom

    @Environment(\.dimensions) private var dimensions

    init(
        tint: Double,
        @ViewBuilder seek: () -> Seek,
        @ViewBuilder bottom: () -> Bottom
    ) {
        self.tint = tint
        self.seek = seek()
        self.bottom = bottom()
    }

    var body: some View {
        GlassEffectContainer(spacing: dimensions.spacing.space8) {
            VStack(spacing: dimensions.spacing.space12) {
                seek
                bottom
            }
            .frame(maxWidth: .infinity)
            .padding(dimensions.spacing.space16)
            .glassEffect(.chrome(tint: tint), in: .rect(cornerRadius: dimensions.radius.radius28))
        }
    }
}
