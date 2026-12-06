# LockOn

SwiftUI camera-app starter project. Open `project.yml` with XcodeGen on macOS, or let the included GitHub Actions workflow generate and build the project.

## Build
1. Commit this folder's contents to a GitHub repository.
2. Run **Actions → Build unsigned LockOn IPA** (or push to `main`).
3. Download the `LockOn-unsigned-IPA` artifact.

The IPA is **unsigned**. It is not installable on a normal iPhone/iPad until it is signed with a valid Apple development/distribution certificate and provisioning profile, or processed by a compatible sideloading workflow.

## Implementation notes / scope
- Vision runs on a dedicated queue; late video frames are discarded. Saliency and face detection seed a normalized subject rectangle. `VNTrackObjectRequest` follows the locked region between frames.
- Vision normalized rectangles use a bottom-left origin. `topLeftRect` flips the Y coordinate for SwiftUI's top-left layout. The preview itself uses `AVCaptureVideoPreviewLayer`'s conversion for tap-to-focus. For exact overlay alignment on all aspect-fill sensor crops and device orientations, production code should route the Vision rect through `previewLayer.layerRectConverted(fromMetadataOutputRect:)`; this starter's overlay uses normalized view coordinates.
- Core Image applies non-destructive filters to the original captured image at render/export time. The editor does not overwrite the original.
- `3:4`, `4:5`, `1:1`, and `9:16` are exposed as capture UI selections; final aspect-ratio cropping is not yet applied in this starter.
- The pose guide is a vector composition aid. The sample requests human-body pose detection but does not yet compute detailed joint-to-guide scoring.
- RAW capture uses the first available raw pixel format. ProRAW availability depends on device hardware and OS support; a production app should check `isAppleProRAWSupported` and provide a separate ProRAW format path.
- Highlight/shadow controls are represented in the editor UI but need dedicated `CIHighlightShadowAdjust` application to affect the render.
- No third-party frameworks or paid APIs are used.
