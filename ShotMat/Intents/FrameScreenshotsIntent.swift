import AppIntents
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Mirrors Framous' `MultiScreenshotTypeAppEnum`.
enum MultiScreenshotTypeAppEnum: String, AppEnum {
    case combined, multiple

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Save Multiple As"
    static var caseDisplayRepresentations: [MultiScreenshotTypeAppEnum: DisplayRepresentation] = [
        .combined: "Combined Image",
        .multiple: "Multiple Separate Images",
    ]
}

/// Mirrors Framous' `FrameScreenshotsIntent`: same title, parameters and output.
struct FrameScreenshotsIntent: AppIntent {
    static var title: LocalizedStringResource = "Frame Screenshot(s)"
    static var description = IntentDescription("Adds device frames around one or more screenshots.")
    static var openAppWhenRun = false

    @Parameter(title: "Screenshots", supportedTypeIdentifiers: ["public.image"])
    var screenshots: [IntentFile]

    @Parameter(title: "Save Multiple As", default: .combined)
    var multiScreenshotType: MultiScreenshotTypeAppEnum

    @Parameter(title: "Spacing", description: "Gap between combined screenshots, as a percentage of their height. 0 uses the app’s setting.", default: 0)
    var spacing: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Frame \(\.$screenshots)") {
            \.$multiScreenshotType
            \.$spacing
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[IntentFile]> {
        let shots = screenshots.compactMap { UIImage(data: $0.data) }.map(Screenshot.init)
        var style = FrameStyle.load()
        if spacing > 0 { style.spacing = Double(spacing) / 100 }
        style.multiOutput = multiScreenshotType == .combined ? .combined : .separate
        let images = FrameRenderer.renderOutputs(shots: shots, style: style, photo: BackgroundPhotoStore.load())
        let files = images.enumerated().compactMap { i, image -> IntentFile? in
            guard let data = image.pngData() else { return nil }
            let name = images.count == 1 ? "Framed Screenshot.png" : "Framed Screenshot \(i + 1).png"
            return IntentFile(data: data, filename: name, type: .png)
        }
        return .result(value: files)
    }
}

struct ShotMatShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: FrameScreenshotsIntent(),
                    phrases: ["Frame screenshots with \(.applicationName)"],
                    shortTitle: "Frame Screenshots",
                    systemImageName: "iphone.gen3")
    }
}
