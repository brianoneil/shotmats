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
        UserDefaults.standard.set(true, forKey: "didShowOnboarding")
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

    func imported(count: Int) {
        guard started else { return }
        PostHogSDK.shared.capture("screenshots_imported", properties: ["image_count": count])
    }

    func exportStarted(_ kind: ExportKind, count: Int) {
        guard started else { return }
        PostHogSDK.shared.capture("export_started", properties: [
            "destination": String(describing: kind), "image_count": count
        ])
    }
}
