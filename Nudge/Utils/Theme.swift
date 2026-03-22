import SwiftUI

/// Sky-themed color palette with breathing aesthetics.
enum Sky {
    // Primary gradient: dawn to day
    static let dawn = Color(red: 1.0, green: 0.78, blue: 0.71)       // Soft peach
    static let morning = Color(red: 0.75, green: 0.82, blue: 0.93)   // Lavender blue
    static let day = Color(red: 0.47, green: 0.71, blue: 0.94)       // Sky blue
    static let dusk = Color(red: 0.58, green: 0.56, blue: 0.78)      // Twilight purple

    // Functional
    static let accent = Color(red: 0.45, green: 0.65, blue: 0.95)    // Clear sky
    static let soft = Color(red: 0.92, green: 0.94, blue: 0.98)      // Cloud white
    static let mist = Color(red: 0.96, green: 0.97, blue: 0.99)      // Mist
    static let text = Color(red: 0.20, green: 0.25, blue: 0.35)      // Deep navy
    static let textSecondary = Color(red: 0.50, green: 0.55, blue: 0.65)
    static let success = Color(red: 0.45, green: 0.80, blue: 0.65)   // Sage green
    static let todo = Color(red: 0.90, green: 0.70, blue: 0.50)      // Warm amber

    // Background gradient
    static var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [mist, soft, morning.opacity(0.3)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // Mic button gradient
    static var micGradient: LinearGradient {
        LinearGradient(
            colors: [dawn, day],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // Recording gradient
    static var recordingGradient: LinearGradient {
        LinearGradient(
            colors: [dawn, Color(red: 1.0, green: 0.60, blue: 0.60)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// Breathing animation modifier — scale + glow pulse together.
struct BreathingEffect: ViewModifier {
    @State private var isBreathing = false
    let intensity: CGFloat
    let duration: Double

    init(intensity: CGFloat = 0.05, duration: Double = 3.0) {
        self.intensity = intensity
        self.duration = duration
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(isBreathing ? 1.0 + intensity : 1.0)
            .onAppear {
                withAnimation(
                    .easeInOut(duration: duration)
                    .repeatForever(autoreverses: true)
                ) {
                    isBreathing = true
                }
            }
    }
}

/// Soft glow behind elements — pulses with breathing.
struct GlowEffect: ViewModifier {
    @State private var isPulsing = false
    let color: Color
    let radius: CGFloat
    let breathing: Bool
    let breathDuration: Double

    init(color: Color, radius: CGFloat, breathing: Bool = false, breathDuration: Double = 3.0) {
        self.color = color
        self.radius = radius
        self.breathing = breathing
        self.breathDuration = breathDuration
    }

    func body(content: Content) -> some View {
        content
            .background(
                Circle()
                    .fill(color.opacity(isPulsing ? 0.25 : 0.12))
                    .blur(radius: isPulsing ? radius * 1.2 : radius)
                    .scaleEffect(isPulsing ? 1.15 : 1.0)
            )
            .onAppear {
                if breathing {
                    withAnimation(
                        .easeInOut(duration: breathDuration)
                        .repeatForever(autoreverses: true)
                    ) {
                        isPulsing = true
                    }
                } else {
                    isPulsing = false
                }
            }
    }
}

extension View {
    func breathing(intensity: CGFloat = 0.03, duration: Double = 3.0) -> some View {
        modifier(BreathingEffect(intensity: intensity, duration: duration))
    }

    func glow(_ color: Color = Sky.accent, radius: CGFloat = 30, breathing: Bool = false, breathDuration: Double = 3.0) -> some View {
        modifier(GlowEffect(color: color, radius: radius, breathing: breathing, breathDuration: breathDuration))
    }
}
