#if os(macOS)
import AppKit
import SwiftUI

/// Owns the actions exposed by the menu bar. A single editor window makes a shared router simpler
/// and more reliable than focus-dependent values: menu items always reflect the live document.
@MainActor
final class MacCommandCenter: ObservableObject {
    static let shared = MacCommandCenter()
    @Published var actions = ShotMatActions()
}

/// Menu commands talk to the editor through this value.
struct ShotMatActions {
    var hasScreenshots: Bool = false
    var hasSelection: Bool = false
    var canMoveLeft: Bool = false
    var canMoveRight: Bool = false
    var isInspectorVisible: Bool = false
    var isExporting: Bool = false

    var newSession: () -> Void = {}
    var openImages: () -> Void = {}
    var chooseFromPhotos: () -> Void = {}
    var pasteScreenshot: () -> Void = {}
    var frameLatest: () -> Void = {}
    var exportImages: () -> Void = {}
    var copyImage: () -> Void = {}
    var shareImage: () -> Void = {}
    var saveToPhotos: () -> Void = {}
    var removeSelected: () -> Void = {}
    var removeAll: () -> Void = {}
    var moveLeft: () -> Void = {}
    var moveRight: () -> Void = {}
    var showPreview: () -> Void = {}
    var toggleInspector: () -> Void = {}
    var selectTab: (InspectorTab) -> Void = { _ in }
    var zoomIn: () -> Void = {}
    var zoomOut: () -> Void = {}
    var zoomToFit: () -> Void = {}
    var actualSize: () -> Void = {}
}

struct ShotMatCommands: Commands {    @ObservedObject private var center = MacCommandCenter.shared

    private var actions: ShotMatActions? { center.actions }

    private var hasScreenshots: Bool { actions?.hasScreenshots == true }
    private var canExport: Bool { hasScreenshots && actions?.isExporting != true }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Session") { actions?.newSession() }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!hasScreenshots)
        }

        CommandGroup(after: .newItem) {
            Button("Open Images…") { actions?.openImages() }
                .keyboardShortcut("o", modifiers: .command)
            Button("Choose from Photos…") { actions?.chooseFromPhotos() }
        }

        CommandGroup(replacing: .saveItem) {
            Button("Export Images…") { actions?.exportImages() }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(!canExport)
        }

        // Keep the standard Edit menu intact for text fields in the inspector; screenshot
        // paste/copy live beside it with explicit modifiers.
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Paste Screenshot") { actions?.pasteScreenshot() }
                .keyboardShortcut("v", modifiers: [.command, .shift])
            Button("Copy Framed Image") { actions?.copyImage() }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(!canExport)
            Button("Share Framed Image…") { actions?.shareImage() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!canExport)
        }

        CommandMenu("Screenshot") {
            Button("Frame Latest Screenshot") { actions?.frameLatest() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            Divider()
            Button("Move Left") { actions?.moveLeft() }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                .disabled(actions?.canMoveLeft != true)
            Button("Move Right") { actions?.moveRight() }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                .disabled(actions?.canMoveRight != true)
            Divider()
            Button("Remove Selected Screenshot") { actions?.removeSelected() }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(actions?.hasSelection != true)
            Button("Remove All Screenshots…") { actions?.removeAll() }
                .keyboardShortcut(.delete, modifiers: [.command, .shift])
                .disabled(!hasScreenshots)
        }

        CommandGroup(after: .toolbar) {
            Button("Show Preview") { actions?.showPreview() }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(!hasScreenshots)
            Button(actions?.isInspectorVisible == true ? "Hide Inspector" : "Show Inspector") {
                actions?.toggleInspector()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(!hasScreenshots)
            Divider()
            Button("Zoom In") { actions?.zoomIn() }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(!hasScreenshots)
            Button("Zoom Out") { actions?.zoomOut() }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(!hasScreenshots)
            Button("Zoom to Fit") { actions?.zoomToFit() }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(!hasScreenshots)
            Button("Actual Size") { actions?.actualSize() }
                .keyboardShortcut("0", modifiers: [.command, .option])
                .disabled(!hasScreenshots)
            Divider()
            Button("Frame Inspector") { actions?.selectTab(.frame) }
                .keyboardShortcut("1", modifiers: .command)
                .disabled(!hasScreenshots)
            Button("Background Inspector") { actions?.selectTab(.background) }
                .keyboardShortcut("2", modifiers: .command)
                .disabled(!hasScreenshots)
            Button("Shadow Inspector") { actions?.selectTab(.shadow) }
                .keyboardShortcut("3", modifiers: .command)
                .disabled(!hasScreenshots)
            Button("Layout Inspector") { actions?.selectTab(.layout) }
                .keyboardShortcut("4", modifiers: .command)
                .disabled(!hasScreenshots)
            Button("Export Inspector") { actions?.selectTab(.export) }
                .keyboardShortcut("5", modifiers: .command)
                .disabled(!hasScreenshots)
        }

        CommandGroup(replacing: .help) {
            Button("ShotMats Help") {
                if let url = URL(string: "https://shotmats.com") { NSWorkspace.shared.open(url) }
            }
            .keyboardShortcut("?", modifiers: .command)
        }
    }
}
#endif
