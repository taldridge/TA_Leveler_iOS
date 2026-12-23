import SwiftUI

/// Night-vision palette: black background, red-only foreground.
/// No white, no blue/green channel worth mentioning — used at a
/// telescope mount in the dark. System controls (picker, toggle,
/// text fields, nav bar) must be tinted/foreground-styled from
/// here; defaults are bright white/blue.
enum Theme {
    static let background = Color.black
    static let card = Color(red: 0.07, green: 0.01, blue: 0.01)
    static let accent = Color(red: 0.85, green: 0.12, blue: 0.06)
    static let accentRed = Color(red: 1.0, green: 0.18, blue: 0.10)
    static let primaryText = Color(red: 0.95, green: 0.28, blue: 0.18)
    static let secondaryText = Color(red: 0.62, green: 0.16, blue: 0.11)
    static let controlBackground = Color(red: 0.14, green: 0.02, blue: 0.02)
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
