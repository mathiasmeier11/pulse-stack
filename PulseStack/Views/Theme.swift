import PulseStackCore
import SwiftUI

/// Même famille visuelle que Pulse Timer, en vert.
enum Theme {
    static let bg = Color(hex: 0x09090B)
    static let card = Color(hex: 0x17171B)
    static let line = Color(hex: 0x2A2A31)
    static let muted = Color(hex: 0x9A9AA5)
    static let accent = Color(hex: 0x1FE0A4)
    static let red = Color(hex: 0xFF4D5C)
    static let orange = Color(hex: 0xFF8A3D)
    static let yellow = Color(hex: 0xFFB21E)
    static let blue = Color(hex: 0x5AA9FF)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension View {
    func display(_ style: Font.TextStyle) -> some View { font(.system(style).weight(.heavy).width(.condensed)) }

    func card(_ border: Color = Theme.line) -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(border))
    }

    func pulseForm() -> some View { scrollContentBackground(.hidden).background(Theme.bg) }
}

extension Ingredient {
    var color: Color {
        switch self {
        case .creatine, .betaAlanine: return Theme.blue
        case .whey, .collagen: return Theme.yellow
        case .eaa, .bcaa, .arginine, .carnitine: return Theme.orange
        case .maltodextrin, .electrolytes, .caffeine: return Theme.red
        default: return Theme.accent
        }
    }
}

extension Focus {
    var icon: String {
        switch self {
        case .strength: return "dumbbell.fill"
        case .gymnastics: return "figure.gymnastics"
        case .flexibility: return "figure.flexibility"
        case .agility: return "figure.agility"
        case .running: return "figure.run"
        case .cardio: return "heart.fill"
        case .other: return "figure.mixed.cardio"
        }
    }
}

extension AlertKind {
    var color: Color {
        switch self {
        case .discard, .medical: return Theme.red
        case .wontFinish, .check: return Theme.orange
        case .finishFirst: return Theme.yellow
        case .rebuy: return Theme.blue
        }
    }
    var icon: String {
        switch self {
        case .discard: return "trash.fill"
        case .medical: return "stethoscope"
        case .check: return "eye.fill"
        case .wontFinish: return "hourglass"
        case .finishFirst: return "clock.badge.exclamationmark.fill"
        case .rebuy: return "cart.fill"
        }
    }
}

struct ProductImage: View {
    @Environment(AppStore.self) private var store
    var product: Product
    var size: CGFloat = 56

    var body: some View {
        Group {
            if let image = store.image(for: product) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    product.ingredient.color.opacity(0.18)
                    Image(systemName: product.form.portable ? "pills.fill" : "takeoutbag.and.cup.and.straw.fill")
                        .font(.system(size: size * 0.38)).foregroundStyle(product.ingredient.color)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.25))
        .accessibilityHidden(true)
    }
}

func clock(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

let weekdayNames = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"]

/// Minutes depuis minuit ↔ DatePicker
struct TimeField: View {
    var title: String
    @Binding var minutes: Int
    var body: some View {
        DatePicker(title, selection: Binding(
            get: { Day(Date()).date(minutes: minutes) },
            set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); minutes = c.hour! * 60 + c.minute! }
        ), displayedComponents: .hourAndMinute)
    }
}
