import SwiftUI

/// Night-friendly palette: near-black background, amber/red accents,
/// no bright white surfaces (used at a telescope mount in the dark).
enum Theme {
    static let background = Color.black
    static let card = Color(red: 0.08, green: 0.05, blue: 0.04)
    static let accent = Color(red: 1.0, green: 0.55, blue: 0.15)   // amber
    static let accentRed = Color(red: 1.0, green: 0.30, blue: 0.20)
    static let primaryText = Color(red: 1.0, green: 0.75, blue: 0.55)
    static let secondaryText = Color(red: 0.75, green: 0.50, blue: 0.38)
}
