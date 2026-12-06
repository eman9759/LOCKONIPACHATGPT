import SwiftUI
import AVFoundation

struct ContentView: View {
    @EnvironmentObject var camera: CameraViewModel
    @State private var showPosePicker = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if camera.permissionDenied {
                ContentUnavailableView("Camera access needed", systemImage: "camera.fill",
                                       description: Text("Enable camera access for LockOn in Settings."))
            } else {
                CameraPreviewView(camera: camera).ignoresSafeArea()
                FrameOverlayView().environmentObject(camera).ignoresSafeArea()
                PoseOverlayView(pose: camera.poseGuide).ignoresSafeArea()
                VStack(spacing: 0) {
                    topBar
                    Spacer()
                    if camera.showLevel { level }
                    if camera.manualControls { manualPanel }
                    bottomControls
                }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 10)
            }
        }
        .sheet(isPresented: $camera.showEditor) { FilmEditorView().environmentObject(camera) }
        .confirmationDialog("Pose Guide", isPresented: $showPosePicker, titleVisibility: .visible) {
            ForEach(["Off", "Standing Portrait", "Seated", "Walking", "Framing Subject"], id: \.self) { item in
                Button(item) { camera.poseGuide = item }
            }
        }
        .statusBarHidden()
    }

    private var topBar: some View {
        HStack {
            Text("LOCKON").font(.system(size: 17, weight: .black, design: .rounded)).tracking(2)
            Spacer()
            Button { camera.showGrid.toggle() } label: { Image(systemName: "grid").foregroundStyle(camera.showGrid ? Color(hex: 0xFFD60A) : .white) }
            Button { camera.showLevel.toggle() } label: { Image(systemName: "level").foregroundStyle(camera.showLevel ? Color(hex: 0xFFD60A) : .white) }
            Button { camera.manualControls.toggle() } label: {
                Text("PRO").font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(camera.manualControls ? .black : Color(hex: 0xFFD60A))
                    .padding(.horizontal, 11).padding(.vertical, 7)
                    .background(camera.manualControls ? Color(hex: 0xFFD60A) : .ultraThinMaterial, in: Capsule())
            }
        }.padding(12).background(.ultraThinMaterial, in: Capsule())
    }

    private var level: some View {
        HStack(spacing: 10) {
            Image(systemName: "level")
            Rectangle().fill(abs(camera.levelDegrees) < 1.5 ? .green : .white.opacity(0.5))
                .frame(width: 70, height: 2)
                .rotationEffect(.degrees(camera.levelDegrees))
            Text("\(camera.levelDegrees, format: .number.precision(.fractionLength(1)))°")
                .font(.system(.caption, design: .monospaced))
        }.padding(9).background(.ultraThinMaterial, in: Capsule()).padding(.bottom, 8)
    }

    private var manualPanel: some View {
        VStack(spacing: 8) {
            HStack {
                Text("SHUTTER  1/\(Int(1 / max(camera.shutter, 0.0001)))")
                Slider(value: Binding(get: { camera.shutter }, set: camera.setShutter), in: 1.0/4000...1.0/15)
            }
            HStack {
                Text("ISO  \(Int(camera.iso))")
                Slider(value: Binding(get: { camera.iso }, set: camera.setISO), in: 50...1600)
            }
            HStack {
                Text("EV  \(camera.exposureBias, specifier: "%.1f")")
                Slider(value: Binding(get: { Double(camera.exposureBias) }, set: { camera.setBias(Float($0)) }), in: -3...3)
            }
            HStack {
                Button("Flash: \(flashTitle)") { camera.cycleFlash() }
                Spacer()
                Toggle("RAW", isOn: $camera.rawEnabled).labelsHidden()
                Text("RAW").font(.caption2)
            }
        }.font(.system(size: 11, weight: .medium, design: .monospaced))
            .padding(12).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            .padding(.bottom, 8)
    }
    private var flashTitle: String {
        switch camera.flashMode { case .auto: "Auto"; case .on: "On"; default: "Off" }
    }

    private var bottomControls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                ForEach([0.5, 1.0, 2.0, 3.0], id: \.self) { factor in
                    Button("\(factor, specifier: "%.1f")x") { camera.setZoom(factor) }
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(abs(camera.zoom - factor) < 0.12 ? Color(hex: 0xFFD60A) : .ultraThinMaterial, in: Capsule())
                        .foregroundStyle(abs(camera.zoom - factor) < 0.12 ? .black : .white)
                }
                Spacer()
                Menu {
                    ForEach(["3:4", "4:5", "1:1", "9:16"], id: \.self) { ratio in
                        Button(ratio) { camera.aspect = ratio }
                    }
                } label: {
                    Text(camera.aspect).font(.system(.caption, design: .monospaced).bold())
                        .padding(8).background(.ultraThinMaterial, in: Capsule())
                }
            }
            HStack {
                Button { showPosePicker = true } label: {
                    Image(systemName: "figure.stand").font(.title3).frame(width: 48, height: 48)
                        .background(.ultraThinMaterial, in: Circle())
                }
                Button { camera.autoFrame() } label: {
                    Label("Auto Frame", systemImage: "viewfinder").font(.caption.bold())
                        .padding(.horizontal, 12).padding(.vertical, 12)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                Spacer()
                Button { camera.capture() } label: {
                    ZStack {
                        Circle().stroke(.white, lineWidth: 4).frame(width: 72, height: 72)
                        Circle().fill(.white).frame(width: 58, height: 58)
                    }
                }.accessibilityLabel("Take photo")
                Spacer()
                Button { camera.showEditor = camera.originalImage != nil } label: {
                    Group {
                        if let image = camera.capturedImage {
                            Image(uiImage: image).resizable().scaledToFill()
                        } else {
                            Image(systemName: "photo").font(.title3)
                        }
                    }
                    .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.7), lineWidth: 1))
                }
            }
        }.padding(12).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
    }
}
