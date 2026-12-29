import SwiftUI

/// Approved website artwork, displayed through a coin-only viewport. The original
/// bitmap is unchanged; its raster wordmark/strapline are outside the viewport.
/// The heading and strapline in GameView are real, scalable accessible text.
struct BrandCoinOpening: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDimFlashingLights) private var dimFlashingLights
    @State private var appeared = false
    var body: some View {
        GeometryReader { geometry in
            Image("BrandHero").resizable()
                .frame(width: geometry.size.width * 1254 / 700, height: geometry.size.width * 1254 / 700)
                .offset(x: -geometry.size.width * 270 / 700, y: -geometry.size.width * 90 / 700)
        }.aspectRatio(700.0 / 690.0, contentMode: .fit)
            .clipped()
            #if os(watchOS)
            .frame(maxWidth: 100)
            #else
            .frame(maxWidth: 150)
            #endif
            .frame(maxWidth: .infinity)
            .scaleEffect(reduceMotion || dimFlashingLights || appeared ? 1 : 0.97)
            .animation(reduceMotion || dimFlashingLights ? nil : .easeOut(duration: 0.55), value: appeared)
            .onAppear { appeared = true }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
