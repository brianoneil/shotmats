#if os(iOS)
import SwiftUI

/// Drop-target chrome for full screen: shown only while a screenshot drag is over the preview.
struct FullScreenDropHighlight: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 10) {
                Image(systemName: "plus.rectangle.on.rectangle")
                    .font(.system(size: 28, weight: .semibold))
                Text("Drop screenshots")
                    .font(.headline.weight(.semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Drop screenshots")
    }
}

#endif
