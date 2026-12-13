import SwiftUI
import UIKit

// The weekly ad is never shown inside the app: no page images, no PDFs, no thumbnails. The app
// links out to the store's own flyer page, so the flyer stays on the store's site (decided
// 2026-11-01). It opens in Safari itself, not Safari's in-app viewer (2026-12-13): a viewer
// that can browse anywhere counts as "unrestricted web access" on Apple's age rating, which
// would rate the app above 4+. Recipe Aha made the same call.

/// The card at the top of a store page: "Weekly ad · On H Mart's site · 2 days left".
struct FlyerCard: View {
    let store: Store
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: Space.m) {
                Image(systemName: "newspaper")
                    .font(.app(.title3)).foregroundStyle(Palette.muted)
                    .frame(width: 48, height: 48)
                    .background(Palette.raised, in: RoundedRectangle(cornerRadius: Radius.small))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Weekly ad").font(.app(.headline)).foregroundStyle(Palette.ink)
                    Text(detail).font(.app(.subheadline)).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.app(.subheadline, .semibold)).foregroundStyle(Palette.muted)
                    .accessibilityHidden(true)
            }
            .padding(Space.m)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.large))
            .overlay(RoundedRectangle(cornerRadius: Radius.large).strokeBorder(Palette.line.opacity(0.7)))
            .contentShape(RoundedRectangle(cornerRadius: Radius.large))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens \(store.name)'s weekly ad on their site")
    }

    private var detail: String {
        var parts = ["On \(store.name)'s site"]
        if store.readThisWeek, let through = Dates.date(store.through) {
            let cal = Calendar.current
            let left = (cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: through)).day ?? 0) + 1
            if left == 1 { parts.append("Ends today") }
            else if left > 1 { parts.append("\(left) days left") }
        }
        return parts.joined(separator: " · ")
    }
}

/// Opens the store's flyer page in Safari. Setting `isPresented` opens it once and resets.
struct FlyerPresenter: ViewModifier {
    let store: Store
    @Binding var isPresented: Bool
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) { _, open in
                guard open else { return }
                Analytics.track("Opened Weekly Ad", ["store": store.id])
                if let url = store.flyerLinkURL { openURL(url) }
                isPresented = false
            }
    }
}

extension View {
    func flyer(for store: Store, isPresented: Binding<Bool>) -> some View {
        modifier(FlyerPresenter(store: store, isPresented: isPresented))
    }
}
