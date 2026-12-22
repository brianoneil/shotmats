import Foundation

/// The frame applied to one screenshot.
enum FrameChoice: Codable, Hashable {
    case device(id: String, finish: String)
    case genericPhone
    case genericTablet
    case browser
    case none

    var title: String {
        switch self {
        case let .device(id, finish):
            guard let spec = DeviceCatalog.spec(id) else { return "Device" }
            return "\(spec.name) – \(finish)"
        case .genericPhone: return "Generic Phone"
        case .genericTablet: return "Generic Tablet"
        case .browser: return "Browser Window"
        case .none: return "No Frame"
        }
    }

    var deviceID: String? {
        if case let .device(id, _) = self { return id }
        return nil
    }
}

struct FrameMatches {
    var exact: [DeviceSpec] = []
    var aspect: [DeviceSpec] = []
}

/// Matches screenshots to devices the way Framous groups them:
/// "Exact Resolution Matches" first, then "Aspect Ratio Matches".
enum FrameMatcher {
    static let aspectTolerance = 0.006

    static func matches(for size: PixelSize) -> FrameMatches {
        var result = FrameMatches()
        for spec in DeviceCatalog.all {
            let candidates = spec.matchSizes
            if candidates.contains(size) {
                result.exact.append(spec)
            } else if candidates.contains(where: { abs($0.aspect - size.aspect) < aspectTolerance }) {
                result.aspect.append(spec)
            }
        }
        // Newest first; catalog order breaks ties (so flat "Unfolded" beats the half-open postures).
        let newestFirst: (DeviceSpec, DeviceSpec) -> Bool = {
            $0.year != $1.year ? $0.year > $1.year : DeviceCatalog.order(of: $0.id) < DeviceCatalog.order(of: $1.id)
        }
        result.exact.sort(by: newestFirst)
        result.aspect.sort(by: newestFirst)
        return result
    }

    static func defaultChoice(for size: PixelSize) -> FrameChoice {
        let m = matches(for: size)
        if let spec = m.exact.first ?? m.aspect.first {
            return .device(id: spec.id, finish: spec.finishes[0].id)
        }
        let ratio = Double(min(size.width, size.height)) / Double(max(size.width, size.height, 1))
        if size.isLandscape {
            return ratio < 0.8 ? .browser : .none
        }
        if ratio < 0.6 { return .genericPhone }
        if ratio < 0.85 { return .genericTablet }
        return .none
    }
}
