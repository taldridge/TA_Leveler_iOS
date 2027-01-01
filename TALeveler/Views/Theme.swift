import SwiftUI

/// Night-vision palette: black background, red-only foreground.
/// No white, no blue/green channel worth mentioning — used at a
/// telescope mount in the dark. System controls (picker, toggle,
/// text fields, nav bar) must be tinted/foreground-styled from
/// here; defaults are bright white/blue.
enum Theme {
    /// Day/night switch (Tomm Dec 24): night = red-only, day =
    /// high-contrast light. Stored; default night.
    /// Set synchronously by ContentView from @AppStorage before
    /// children render; UserDefaults alone does not invalidate views.
    static var currentNight = true
    static var night: Bool { currentNight }
    static var background: Color { night ? .black : Color(white: 0.96) }
    static var card: Color { night ? Color(red: 0.07, green: 0.01, blue: 0.01) : .white }
    static var accent: Color { night ? Color(red: 0.85, green: 0.12, blue: 0.06) : Color(red: 0.65, green: 0.04, blue: 0.02) }
    static var accentRed: Color { night ? Color(red: 1.0, green: 0.18, blue: 0.10) : Color(red: 0.80, green: 0.05, blue: 0.02) }
    static var primaryText: Color { night ? Color(red: 0.95, green: 0.28, blue: 0.18) : Color(white: 0.08) }
    static var secondaryText: Color { night ? Color(red: 0.62, green: 0.16, blue: 0.11) : Color(white: 0.22) }
    static var controlBackground: Color { night ? Color(red: 0.14, green: 0.02, blue: 0.02) : Color(white: 0.90) }
}

extension View {
    /// Text field in night palette (system roundedBorder is white).
    func nightField() -> some View {
        self
            .foregroundStyle(Theme.primaryText)
            .tint(Theme.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Theme.controlBackground)
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

/// Night-safe toggle: no white thumb. Day mode: high contrast.
struct NightToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
                .foregroundStyle(Theme.primaryText)
            Spacer()
            RoundedRectangle(cornerRadius: 16)
                .fill(configuration.isOn ? Theme.accent : Theme.controlBackground)
                .frame(width: 52, height: 32)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle()
                        .fill(Theme.night ? Color(red: 0.45, green: 0.03, blue: 0.02) : Color.white)
                        .overlay(Circle().stroke(Theme.accent, lineWidth: 1.5))
                        .frame(width: 26, height: 26)
                        .padding(3)
                }
                .onTapGesture { configuration.isOn.toggle() }
        }
    }
}

/// One visually distinct primary action per screen (Von Restorff),
/// 48pt tall target (Fitts).
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(Theme.night ? Color.black : Color.white)
            .frame(minHeight: 48)
            .padding(.horizontal, 18)
            .background(Theme.accentRed.opacity(configuration.isPressed ? 0.7 : 1))
            .clipShape(Capsule())
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(Theme.primaryText)
            .frame(minHeight: 48)
            .padding(.horizontal, 18)
            .background(Theme.controlBackground.opacity(configuration.isPressed ? 0.7 : 1))
            .clipShape(Capsule())
    }
}
