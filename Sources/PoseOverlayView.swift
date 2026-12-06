import SwiftUI

struct PoseOverlayView: View {
    let pose: String
    var body: some View {
        GeometryReader { geo in
            if pose != "Off" {
                let w = geo.size.width * 0.34
                let h = geo.size.height * 0.62
                ZStack {
                    poseShape(in: CGSize(width: w, height: h))
                        .stroke(Color.white.opacity(0.48), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                        .frame(width: w, height: h)
                    Text(pose.uppercased()).font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.7)).offset(y: h/2 + 14)
                }.position(x: geo.size.width/2, y: geo.size.height/2)
            }
        }.allowsHitTesting(false)
    }

    private func poseShape(in size: CGSize) -> Path {
        let x = size.width, y = size.height, c = size.width / 2
        return Path { p in
            p.addEllipse(in: CGRect(x: c-x*0.10, y: y*0.02, width: x*0.20, height: y*0.16))
            p.move(to: CGPoint(x: c, y: y*0.18)); p.addLine(to: CGPoint(x: c, y: y*0.62))
            p.move(to: CGPoint(x: c, y: y*0.29)); p.addLine(to: CGPoint(x: x*0.15, y: y*0.48))
            p.move(to: CGPoint(x: c, y: y*0.29)); p.addLine(to: CGPoint(x: x*0.85, y: y*0.48))
            p.move(to: CGPoint(x: c, y: y*0.62)); p.addLine(to: CGPoint(x: x*0.25, y: y*0.98))
            p.move(to: CGPoint(x: c, y: y*0.62)); p.addLine(to: CGPoint(x: x*0.75, y: y*0.98))
        }
    }
}
