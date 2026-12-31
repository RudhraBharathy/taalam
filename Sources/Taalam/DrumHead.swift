import SwiftUI

struct DrumHead: View {
    let bass: Bool

    var body: some View {
        Canvas { context, size in
            let radius = size.width * (bass ? 0.48 : 0.413)
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: radius / 100, y: radius / 100)
            let rim = bass ? Color(red: 0.22, green: 0.32, blue: 0.30) : Color(red: 0.58, green: 0.22, blue: 0.10)
            let hide = Color(red: 0.95, green: 0.81, blue: 0.59)
            let black = Color(red: 0.12, green: 0.13, blue: 0.13)
            func disc(_ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: -r, y: -r, width: 2*r, height: 2*r))
            }

            context.fill(disc(100), with: .color(rim))
            for _ in 0..<32 {
                context.stroke(Path { path in
                    path.move(to: CGPoint(x: -8, y: -96))
                    path.addLine(to: CGPoint(x: 0, y: -84))
                    path.addLine(to: CGPoint(x: 8, y: -96))
                }, with: .color(hide), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                context.rotate(by: .degrees(360 / 32))
            }
            context.fill(disc(84), with: .radialGradient(Gradient(colors: [.white, hide]),
                                                         center: .zero, startRadius: 0, endRadius: 88))
            context.stroke(disc(81), with: .color(.white.opacity(0.63)), lineWidth: 2)
            context.stroke(disc(68), with: .color(rim.opacity(0.35)), lineWidth: 1)
            if bass { context.translateBy(x: 17, y: -4) }
            let center: CGFloat = bass ? 31 : 35
            context.fill(disc(center), with: .color(black))
            for r in stride(from: center - 2, through: 6, by: -3) {
                context.stroke(disc(r), with: .color(.white.opacity(0.12)), lineWidth: 0.65)
            }
        }
        .shadow(color: .black.opacity(0.19), radius: 5, y: 5)
    }
}
