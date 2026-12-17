import SwiftUI

struct RadialRingView<CenterContent: View>: View {
    let halfHourOnMask: [Bool]
    let nowMin: Int?
    @ViewBuilder let centerContent: () -> CenterContent

    init(
        halfHourOnMask: [Bool],
        nowMin: Int?,
        @ViewBuilder centerContent: @escaping () -> CenterContent
    ) {
        self.halfHourOnMask = halfHourOnMask
        self.nowMin = nowMin
        self.centerContent = centerContent
    }

    var body: some View {
        ZStack {
            GeometryReader { geo in
                let size = min(geo.size.width, geo.size.height)
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                let tickRadius = size * 0.405
                let labelRadius = size * 0.485
                let dotRadius = size * 0.472

                // 48 half-hour radial ticks (clockwise from 00 at top)
                ForEach(0..<48, id: \.self) { index in
                    let isOn = index < halfHourOnMask.count ? halfHourOnMask[index] : false
                    let angleDeg = Double(index) * 7.5
                    let angleRad = (angleDeg - 90.0) * .pi / 180.0
                    let r = isOn ? tickRadius : tickRadius
                    let tickX = center.x + CGFloat(cos(angleRad)) * r
                    let tickY = center.y + CGFloat(sin(angleRad)) * r

                    Capsule()
                        .fill(isOn ? DesignTokens.yellowScale : Color.white.opacity(0.28))
                        .frame(width: isOn ? 5.2 : 2.2, height: isOn ? 22 : 13)
                        .rotationEffect(.degrees(angleDeg))
                        .position(x: tickX, y: tickY)
                }

                // Cardinal hour labels: 00 (top), 06 (right), 12 (bottom), 18 (left)
                ForEach([(0, "00"), (90, "06"), (180, "12"), (270, "18")], id: \.0) { deg, label in
                    let rad = (Double(deg) - 90.0) * .pi / 180.0
                    let lx = center.x + CGFloat(cos(rad)) * labelRadius
                    let ly = center.y + CGFloat(sin(rad)) * labelRadius
                    Text(label)
                        .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.45))
                        .position(x: lx, y: ly)
                }

                // Current Kyiv time white dot
                if let nowMin {
                    let clamped = max(0, min(1440, nowMin))
                    let deg = (Double(clamped) / 1440.0) * 360.0
                    let rad = (deg - 90.0) * .pi / 180.0
                    let dx = center.x + CGFloat(cos(rad)) * dotRadius
                    let dy = center.y + CGFloat(sin(rad)) * dotRadius

                    Circle()
                        .fill(Color.white)
                        .frame(width: 7, height: 7)
                        .shadow(color: .black.opacity(0.4), radius: 2, x: 0, y: 1)
                        .position(x: dx, y: dy)
                }
            }

            centerContent()
                .padding(.horizontal, 44)
        }
        .frame(height: 252)
        .accessibilityElement(children: .combine)
    }
}
