// GlassSupport.swift: uses Liquid Glass on macOS 26 and close equivalents on older systems.

import SwiftUI // The interface framework.

/// Small helpers that hide the difference between macOS versions.
extension View {
    /// Places the view on a floating rounded panel.
    @ViewBuilder // Allows a different view for each system.
    func floatingPanel(cornerRadius: CGFloat = 22) -> some View { // Return the finished panel.
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) // The panel's outline.
        if #available(macOS 26, *) { // Liquid Glass exists here.
            glassEffect(.regular, in: shape) // Use real Liquid Glass.
        } else { // Older systems need a substitute.
            background(.regularMaterial, in: shape) // Use the standard translucent material.
                .overlay(shape.strokeBorder(.separator)) // Add a thin edge.
                .shadow(color: .black.opacity(0.12), radius: 10, y: 4) // Lift it off the page.
        }
    }

    /// Styles the main button in a panel.
    @ViewBuilder // Allows a different style for each system.
    func primaryButton() -> some View { // Return the styled button.
        if #available(macOS 26, *) { // Glass buttons exist here.
            buttonStyle(.glassProminent) // Use the tinted glass style.
        } else { // Older systems need a substitute.
            buttonStyle(.borderedProminent) // Use the standard prominent style.
        }
    }

    /// Styles a supporting button in a panel.
    @ViewBuilder // Allows a different style for each system.
    func secondaryButton() -> some View { // Return the styled button.
        if #available(macOS 26, *) { // Glass buttons exist here.
            buttonStyle(.glass) // Use the clear glass style.
        } else { // Older systems need a substitute.
            buttonStyle(.bordered) // Use the standard style.
        }
    }
}
