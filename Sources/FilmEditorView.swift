import SwiftUI

struct FilmEditorView: View {
    @EnvironmentObject var camera: CameraViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let image = camera.renderedImage() {
                        Image(uiImage: image).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .padding(.horizontal)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(FilmLook.allCases) { look in
                                Button(look.rawValue) { camera.filmLook = look }
                                    .font(.caption.bold()).padding(.horizontal, 14).padding(.vertical, 9)
                                    .background(camera.filmLook == look ? Color(hex: 0xFFD60A) : .white.opacity(0.12), in: Capsule())
                                    .foregroundStyle(camera.filmLook == look ? .black : .white)
                            }
                        }.padding(.horizontal)
                    }
                    Group {
                        slider("Exposure", value: $camera.exposure, range: -2...2)
                        slider("Contrast", value: $camera.contrast, range: 0.5...1.8)
                        slider("Highlights", value: $camera.highlights, range: -1...1)
                        slider("Shadows", value: $camera.shadows, range: -1...1)
                        slider("Temperature", value: $camera.temperature, range: -100...100)
                        slider("Grain", value: $camera.grain, range: 0...30)
                        slider("Vignette", value: $camera.vignette, range: 0...2)
                    }.padding(.horizontal)
                    Picker("Print border", selection: $camera.border) {
                        ForEach(PrintBorder.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.menu).tint(Color(hex: 0xFFD60A)).padding(.horizontal)
                    Button {
                        camera.saveToPhotos()
                        dismiss()
                    } label: {
                        Label("Save to Photos", systemImage: "square.and.arrow.down")
                            .font(.headline).frame(maxWidth: .infinity).padding()
                            .background(Color(hex: 0xFFD60A), in: Capsule()).foregroundStyle(.black)
                    }.padding(.horizontal)
                }.padding(.vertical)
            }
            .background(Color.black)
            .navigationTitle("Film Lab").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() } } }
        }.preferredColorScheme(.dark)
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(value.wrappedValue, format: .number.precision(.fractionLength(1)))
                    .font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
            }
            Slider(value: value, in: range).tint(Color(hex: 0xFFD60A))
        }
    }
}
