import SwiftUI
import UIKit

/// Colour tokens from spec/design.md. Each follows the system light/dark setting.
extension Color {
    static let lensBackground = Color(light: 0xFFFFFF, dark: 0x000000)
    static let lensSurface = Color(light: 0xF2F2F7, dark: 0x1C1C1E)
    static let lensTextPrimary = Color(light: 0x000000, dark: 0xFFFFFF)
    static let lensTextSecondary = Color(light: 0x6C6C70, dark: 0xAEAEB2)
    static let lensSeparator = Color(light: 0xC6C6C8, dark: 0x38383A)
    static let lensAccent = Color(light: 0xFF2D55, dark: 0xFF375F)
    static let lensDetailBackground = Color(rgb: 0x000000)

    init(rgb: UInt32) {
        self.init(uiColor: UIColor(rgb: rgb))
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    /// Parses `#RRGGBB`. Falls back to gray.
    init(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        self.init(rgb: UInt32(digits, radix: 16) ?? 0x808080)
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// Type scale from spec/design.md. All styles scale with Dynamic Type.
extension Font {
    /// 28 / bold
    static let lensTitle = Font.title.bold()
    /// 17 / semibold
    static let lensHeadline = Font.headline
    /// 17 / regular
    static let lensBody = Font.body
    /// 15 / regular
    static let lensSubhead = Font.subheadline
    /// 12 / regular
    static let lensCaption = Font.caption
}

enum Metrics {
    static let sideMargin: CGFloat = 16
    static let cardGap: CGFloat = 16
    static let cardRadius: CGFloat = 12
    static let swatchRadius: CGFloat = 8
    static let buttonRadius: CGFloat = 10
    static let footerHeight: CGFloat = 56
    static let tapTarget: CGFloat = 44

    /// Card image size: full card width, height from the photo ratio clamped to 16:9 ... 4:5.
    static func cardImageSize(for photo: Photo, cardWidth: CGFloat) -> CGSize {
        let ratio = min(max(Double(photo.height) / Double(max(photo.width, 1)), 0.5625), 1.25)
        return CGSize(width: cardWidth, height: (cardWidth * ratio).rounded())
    }
}
