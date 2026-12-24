import PostHog
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

@main
struct ShotMatApp: App {
    init() {
        Analytics.shared.start()
    }

    #if os(macOS)
    @NSApplicationDelegateAdaptor(ShotMatMacAppDelegate.self) private var appDelegate
    @State private var document = ShotMatDocument()

    var body: some Scene {
        Window("ShotMats", id: "main") {
            MacContentView()
                .environment(document)
                .frame(minWidth: 1000, minHeight: 640)
        }
        .defaultSize(width: 1240, height: 780)
        .windowToolbarStyle(.unifiedCompact)
        .windowResizability(.contentMinSize)
        .commands { ShotMatCommands() }

        Window("Preview", id: "preview") {
            MacPreviewWindow()
                .environment(document)
        }
        .defaultSize(width: 980, height: 720)
        .windowToolbarStyle(.unifiedCompact)

        Settings {
            MacSettingsView()
        }
    }
    #else
    @State private var document = ShotMatDocument()
    @State private var showSplash = ShotMatApp.wantsSplash

    /// The launch animation plays on a normal launch. Automated runs that preload images or run
    /// the render self-test skip it (as does `-ShotMatSkipSplash`), so they are not delayed.
    private static var wantsSplash: Bool {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-ShotMatSplashLoop") { return true }
        if args.contains("-ShotMatSkipSplash") || args.contains("-ShotMatDemoImages")
            || args.contains("-ShotMatRenderSelfTest") { return false }
        #endif
        return true
    }

    /// DEBUG-only test hook: `-ShotMatDemoImages <folder>` preloads every PNG/JPEG in that folder,
    /// so layouts can be checked on simulators whose photo picker can't be scripted.
    private func loadDemoImagesIfRequested() {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard document.screenshots.isEmpty,
              let i = args.firstIndex(of: "-ShotMatDemoImages"), args.indices.contains(i + 1) else { return }
        let folder = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let images = files.filter { ["png", "jpg", "jpeg"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { UIImage(contentsOfFile: $0.path) }
        document.add(images)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(document)
                .overlay {
                    if showSplash {
                        SplashView { withAnimation(.easeOut(duration: 0.35)) { showSplash = false } }
                            .transition(.opacity.combined(with: .scale(scale: 1.08)))
                            .zIndex(1)
                    }
                }
                .onOpenURL { url in
                    document.add(ImageImporter.load(urls: [url]))
                }
                .onAppear {
                    loadDemoImagesIfRequested()
                    #if DEBUG
                    RenderSelfTest.runIfRequested()
                    #endif
                }
        }
    }
    #endif
}

/// Shared by the editor and SwiftUI views that depend on asynchronously loaded flags.
@Observable
final class Analytics {
    static let shared = Analytics()
    private var started = false
    private var flagRevision = 0

    private init() {}

    func start() {
        guard !started else { return }
        #if DEBUG
        guard ProcessInfo.processInfo.environment["SHOTMATS_ANALYTICS"] == "1" else { return }
        #endif
        let token = "phc_ySknydtfBmkT79UthMYpUkLsaKkRj6JhomY5CvZuZ5PK"
        guard !token.isEmpty else { return }
        let config = PostHogConfig(projectToken: token, host: "https://us.i.posthog.com")
        config.personProfiles = .never
        // Include SDK lifecycle events so install cohorts can exclude legacy and QA builds.
        config.setBeforeSend { event in
            event.properties["analytics_schema"] = 2
            #if DEBUG
            event.properties["debug_build"] = true
            #endif
            return event
        }
        config.captureScreenViews = false
        config.capturePushNotificationSubscriptions = false
        config.capturePushNotificationOpened = false
        #if os(iOS)
        config.sessionReplay = false
        config.surveys = false
        #endif
        PostHogSDK.shared.onFeatureFlags { [weak self] _ in
            self?.flagRevision += 1
        }
        PostHogSDK.shared.setup(config)
        started = true
    }

    func isEnabled(_ key: String, fallback: Bool = false) -> Bool {
        guard started else { return fallback }
        _ = flagRevision // Register a SwiftUI observation dependency on each flag refresh.
        return PostHogSDK.shared.isFeatureEnabled(key, defaultValue: fallback)
    }

    func capture(_ event: String, _ properties: [String: Any]) {
        guard started else { return }
        PostHogSDK.shared.capture(event, properties: properties)
    }

    func styleChanged(from old: FrameStyle, to style: FrameStyle) {
        if old.backgroundType != style.backgroundType {
            capture("background_changed", ["background": style.backgroundType.rawValue])
        }
        if old.shadowEnabled != style.shadowEnabled {
            capture("shadow_changed", ["shadow_enabled": style.shadowEnabled])
        }
        if old.canvasAspect != style.canvasAspect || old.multiOutput != style.multiOutput ||
            old.scaleMode != style.scaleMode || old.alignment != style.alignment {
            capture("layout_changed", style.layoutProperties)
        }
    }
}

private extension FrameStyle {
    var layoutProperties: [String: Any] {
        ["aspect": canvasAspect.rawValue, "output_mode": multiOutput.rawValue,
         "scale_mode": scaleMode.rawValue, "alignment": alignment.rawValue]
    }
}

extension FrameChoice {
    var analyticsID: String {
        switch self {
        case .device(let id, _): DeviceCatalog.spec(id)?.id ?? "unknown"
        case .genericPhone: "genericPhone"
        case .genericTablet: "genericTablet"
        case .browser: "browser"
        case .none: "none"
        }
    }
}

/// Snapshot only categorical settings. Never retain the document, image data or browser URL.
@MainActor
final class ExportAttempt {
    enum Failure: String { case render, encode, files, photos, copy, sharePreparation, share }
    private let start = ProcessInfo.processInfo.systemUptime
    private var fields: [String: Any]
    private var finished = false
    let expectedCount: Int

    init(_ kind: ExportKind, document: ShotMatDocument) {
        let style = document.style
        let shots = document.screenshots
        expectedCount = style.multiOutput == .separate ? shots.count : 1
        fields = style.layoutProperties
        fields["destination"] = String(describing: kind)
        fields["format"] = "png"
        fields["image_count"] = shots.count
        fields["output_count"] = expectedCount
        fields["background"] = style.backgroundType.rawValue
        fields["shadow_enabled"] = style.shadowEnabled
        let frames = Set(shots.map { $0.frame.analyticsID })
        fields["frame"] = frames.count == 1 ? frames.first : "mixed"
        Analytics.shared.capture("export_started", fields)
    }

    func complete() { finish("export_completed") }
    func cancel() { finish("export_cancelled") }
    func fail(_ stage: Failure, error: Error? = nil) {
        if let error, (error as NSError).domain == NSCocoaErrorDomain,
           (error as NSError).code == NSUserCancelledError {
            cancel()
            return
        }
        fields["error_category"] = stage.rawValue
        finish("export_failed")
    }

    private func finish(_ event: String) {
        guard !finished else { return }
        finished = true
        fields["duration_ms"] = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
        Analytics.shared.capture(event, fields)
    }
}
