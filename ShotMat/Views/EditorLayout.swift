#if os(iOS)
import SwiftUI
import UIKit

/// Hinge posture of a foldable (iPhone Duo). `.unavailable` on regular iPhones and iPads.
enum HingePosture: Equatable {
    case unavailable, closed, partiallyOpen, fullyOpen
}

/// The editor's arrangement for the current device, posture and window size.
enum EditorLayout: Equatable {
    /// Canvas on top, inspector below (iPhone portrait, Duo cover display, portrait or narrow iPad).
    case stacked
    /// Big canvas with a slim inspector sidebar (Duo fully open, iPhone landscape, iPad landscape).
    case studio(sidebarWidth: CGFloat)
    /// Duo half-open like a book: stage on the left page, inspector on the right, split at the hinge.
    case book(hingeX: CGFloat)
    /// Duo open in portrait: the fold runs horizontally, so stage on the top half and controls below.
    case flex(hingeY: CGFloat)

    /// On the rotated cover the system otherwise moves four of the five inspector
    /// buttons to overflow, leaving just Frame visible regardless of selection.
    var compactInspector: Bool {
        if case .studio(let width) = self { return width < 340 }
        return false
    }

    /// Gap kept clear on either side of the fold so nothing interactive sits on the crease.
    static let hingeGutter: CGFloat = Theme.Space.md

    /// - Parameters:
    ///   - size: the editor's laid-out size (inside safe areas).
    ///   - insets: safe-area insets, used to find the physical centre of the display (the fold).
    static func resolve(size: CGSize, insets: EdgeInsets, posture: HingePosture, isPad: Bool) -> EditorLayout {
        #if DEBUG
        if let forced = debugForcedLayout { return forced }
        #endif
        let fullWidth = size.width + insets.leading + insets.trailing
        let fullHeight = size.height + insets.top + insets.bottom
        let landscape = size.width > size.height

        switch posture {
        case .partiallyOpen, .fullyOpen:
            if !landscape {
                return .flex(hingeY: fullHeight / 2 - insets.top)
            }
            if posture == .partiallyOpen {
                return .book(hingeX: fullWidth / 2 - insets.leading)
            }
        case .closed:
            // The vertical toolbar leaves slightly less than 600 pt on the rotated cover.
            // Keep the inspector beside the stage so both can use the full height.
            if landscape && size.width >= 560 { return .studio(sidebarWidth: 300) }
            return .stacked
        case .unavailable:
            break
        }
        guard size.width >= 600 else { return .stacked }
        if posture == .fullyOpen { return .studio(sidebarWidth: 340) }
        // A portrait iPad is tall rather than wide: a full-width canvas over the inspector beats a sidebar.
        if isPad && !landscape { return .stacked }
        let sidebar = isPad ? min(max(size.width * 0.3, 320), 400) : min(max(size.width * 0.31, 290), 340)
        return .studio(sidebarWidth: sidebar)
    }

    #if DEBUG
    /// Debug-only layout override for previewing a posture the simulator cannot produce:
    /// launch with `-ShotMatForceLayout flex|book|studio|stacked`.
    private static var debugForcedLayout: EditorLayout? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-ShotMatForceLayout"), args.indices.contains(index + 1) else {
            return nil
        }
        switch args[index + 1].lowercased() {
        case "flex": return .flex(hingeY: 300)
        case "book": return .book(hingeX: 420)
        case "studio": return .studio(sidebarWidth: 300)
        case "stacked": return .stacked
        default: return nil
        }
    }
    #endif
}

/// Reports the device hinge posture via `UIHingeInteraction` (iOS 27.1+), including the initial state.
struct HingeReader: UIViewRepresentable {
    @Binding var posture: HingePosture

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        if #available(iOS 27.1, *) {
            let interaction = UIHingeInteraction { _, update in
                let next: HingePosture
                switch update.hinge?.status {
                case .closed?: next = .closed
                case .partiallyOpen?: next = .partiallyOpen
                case .fullyOpen?: next = .fullyOpen
                default: next = .unavailable
                }
                if posture != next {
                    withAnimation(.spring(duration: 0.45, bounce: 0.15)) { posture = next }
                }
            }
            view.addInteraction(interaction)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

#endif
