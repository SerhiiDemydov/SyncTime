import SwiftUI

public enum DesignTokens {
    // Colors (from 05_Design_Tokens / Slide 10)
    public static let bgPowerOn = Color(hex: 0xF9E94F)
    public static let bgPowerOff = Color(hex: 0xD6D7DB)
    public static let yellowScale = Color(hex: 0xF6E12F)
    public static let cardDark = Color(hex: 0x121212)
    public static let cardDarkTile = Color(hex: 0x222222)
    public static let whiteSurface = Color(hex: 0xFFFFFF)
    public static let destructiveRed = Color(hex: 0xBF2318)
    public static let mutedBorder = Color.black.opacity(0.10)
    public static let mutedTextOnLight = Color.black.opacity(0.58)
    public static let mutedTextOnDark = Color.white.opacity(0.55)

    // Radii
    public static let radiusCard: CGFloat = 34
    public static let radiusTile: CGFloat = 26
    public static let radiusSheet: CGFloat = 38
    public static let radiusInnerTile: CGFloat = 20

    // Layout
    public static let screenPadding: CGFloat = 16
    public static let primaryButtonHeight: CGFloat = 60
    public static let minTouchTarget: CGFloat = 44
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

/// Custom vector SvitloSync lightning bolt matching Slide 1 & Slide 8
public struct SvitloBoltIcon: View {
    var wingColor: Color = DesignTokens.cardDark
    var coreColor: Color = .white

    public init(wingColor: Color = DesignTokens.cardDark, coreColor: Color = .white) {
        self.wingColor = wingColor
        self.coreColor = coreColor
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Upper-right wing
                Path { p in
                    p.move(to: CGPoint(x: w * 0.588, y: h * 0.146))
                    p.addQuadCurve(
                        to: CGPoint(x: w * 0.629, y: h * 0.229),
                        control: CGPoint(x: w * 0.658, y: h * 0.146)
                    )
                    p.addLine(to: CGPoint(x: w * 0.535, y: h * 0.547))
                    p.addLine(to: CGPoint(x: w * 0.295, y: h * 0.547))
                    p.addQuadCurve(
                        to: CGPoint(x: w * 0.277, y: h * 0.492),
                        control: CGPoint(x: w * 0.248, y: h * 0.547)
                    )
                    p.addLine(to: CGPoint(x: w * 0.500, y: h * 0.188))
                    p.addQuadCurve(
                        to: CGPoint(x: w * 0.588, y: h * 0.146),
                        control: CGPoint(x: w * 0.533, y: h * 0.146)
                    )
                    p.closeSubpath()
                }
                .fill(wingColor)

                // Lower-left wing
                Path { p in
                    p.move(to: CGPoint(x: w * 0.465, y: h * 0.453))
                    p.addLine(to: CGPoint(x: w * 0.705, y: h * 0.453))
                    p.addQuadCurve(
                        to: CGPoint(x: w * 0.723, y: h * 0.508),
                        control: CGPoint(x: w * 0.752, y: h * 0.453)
                    )
                    p.addLine(to: CGPoint(x: w * 0.500, y: h * 0.813))
                    p.addQuadCurve(
                        to: CGPoint(x: w * 0.412, y: h * 0.854),
                        control: CGPoint(x: w * 0.467, y: h * 0.854)
                    )
                    p.addQuadCurve(
                        to: CGPoint(x: w * 0.371, y: h * 0.771),
                        control: CGPoint(x: w * 0.342, y: h * 0.854)
                    )
                    p.closeSubpath()
                }
                .fill(wingColor)

                // Glowing overlap center diamond
                Path { p in
                    p.move(to: CGPoint(x: w * 0.465, y: h * 0.453))
                    p.addLine(to: CGPoint(x: w * 0.563, y: h * 0.453))
                    p.addLine(to: CGPoint(x: w * 0.535, y: h * 0.547))
                    p.addLine(to: CGPoint(x: w * 0.438, y: h * 0.547))
                    p.closeSubpath()
                }
                .fill(coreColor)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Diagonal hatch pattern for "Можливе відключення" slots on the horizontal timeline
public struct DiagonalHatchPattern: View {
    var lineColor: Color = DesignTokens.cardDark.opacity(0.65)
    var backgroundColor: Color = .white

    public var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(backgroundColor))
            let spacing: CGFloat = 5
            var x: CGFloat = -size.height
            while x < size.width + size.height {
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                context.stroke(path, with: .color(lineColor), lineWidth: 1.5)
                x += spacing
            }
        }
    }
}
