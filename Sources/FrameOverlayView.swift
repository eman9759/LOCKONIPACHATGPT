import SwiftUI

struct FrameOverlayView: View {
    @EnvironmentObject var camera: CameraViewModel
    @State private var dragOrigin: CGRect?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if camera.showGrid {
                    Path { p in
                        for i in 1...2 {
                            let x = geo.size.width * CGFloat(i) / 3
                            let y = geo.size.height * CGFloat(i) / 3
                            p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: geo.size.height))
                            p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: geo.size.width, y: y))
                        }
                    }.stroke(.white.opacity(0.35), lineWidth: 0.7)
                }
                if let rect = camera.autoFrameRect {
                    let frame = CGRect(x: rect.minX * geo.size.width, y: rect.minY * geo.size.height,
                                       width: rect.width * geo.size.width, height: rect.height * geo.size.height)
                    RoundedRectangle(cornerRadius: 3).stroke(Color(hex: 0xFFD60A), lineWidth: 2)
                        .frame(width: frame.width, height: frame.height).position(x: frame.midX, y: frame.midY)
                    cornerBrackets(frame)
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .frame(width: frame.width, height: frame.height).position(x: frame.midX, y: frame.midY)
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let base = dragOrigin ?? frame
                                dragOrigin = base
                                let dx = value.translation.width / geo.size.width
                                let dy = value.translation.height / geo.size.height
                                let updated = CGRect(x: min(max(base.minX / geo.size.width + dx, 0), 0.8),
                                                     y: min(max(base.minY / geo.size.height + dy, 0), 0.8),
                                                     width: base.width / geo.size.width,
                                                     height: base.height / geo.size.height)
                                camera.autoFrameRect = updated
                            }
                            .onEnded { _ in
                                dragOrigin = nil
                                if let rect = camera.autoFrameRect { camera.lockCustomFrame(rect) }
                            })
                    Text("SIZE FRAME • RELEASE TO LOCK")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .padding(7).background(.ultraThinMaterial, in: Capsule())
                        .position(x: frame.midX, y: max(18, frame.minY - 18))
                }
                VStack {
                    Spacer()
                    HStack {
                        Text(camera.trackingMessage).font(.system(size: 12, weight: .medium))
                        Spacer()
                        if camera.lockedFrame != nil {
                            Button("Unlock") { camera.clearFrame() }.font(.caption.bold())
                        }
                    }
                    .padding(10).background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 8)
                }
            }
        }.allowsHitTesting(camera.autoFrameRect != nil)
    }

    @ViewBuilder private func cornerBrackets(_ r: CGRect) -> some View {
        let s: CGFloat = 18
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY+s)); p.addLine(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX+s, y: r.minY))
            p.move(to: CGPoint(x: r.maxX-s, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY+s))
            p.move(to: CGPoint(x: r.minX, y: r.maxY-s)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX+s, y: r.maxY))
            p.move(to: CGPoint(x: r.maxX-s, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY-s))
        }.stroke(Color(hex: 0xFFD60A), lineWidth: 3)
    }
}

extension Color {
    init(hex: UInt) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xff)/255, green: Double((hex >> 8) & 0xff)/255, blue: Double(hex & 0xff)/255, opacity: 1)
    }
}
