import SwiftUI

/// "$4.99/lb" in plain bold type, with a smaller dollar sign and unit. With `savings`, the
/// regular price and the percent off sit underneath; the percent off is the one bit of color.
struct PriceTag: View {
    let deal: Deal
    var size: CGFloat = 24
    var relativeTo: Font.TextStyle = .title3
    var savings = false
    /// Left-aligned, for the deal sheet; rows keep it on the right.
    var leading = false

    var body: some View {
        let cents = !deal.amount.hasPrefix("$")
        let number = cents ? deal.amount : String(deal.amount.dropFirst())
        VStack(alignment: leading ? .leading : .trailing, spacing: 3) {
            if !deal.lead.isEmpty {
                Text(deal.lead).font(.app(.caption, .semibold)).foregroundStyle(Palette.muted)
            }
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                if !cents { Text("$").font(.app(size * 0.7, .bold, relativeTo: relativeTo)) }
                Text(number).font(.app(size, .bold, relativeTo: relativeTo))
                if !deal.unit.isEmpty {
                    Text(deal.unit == "ea" ? " ea" : deal.unit).font(.app(size * 0.6, .semibold, relativeTo: relativeTo)).foregroundStyle(Palette.muted)
                }
            }
            .foregroundStyle(Palette.ink)
            // Never one character per line: when a neighbor squeezes it, the price shrinks a little
            // and stays on one line. Callers give it `.layoutPriority(1)` so it rarely has to.
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            if savings {
                // Lead with the US average where there is one; otherwise the store's own percent off.
                if let us = deal.us, us.under > 0 {
                    USAveragePill(under: us.under)
                } else if let off = deal.off {
                    OffPill(percent: off)
                }
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(leading ? .leading : .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        var parts = [deal.spoken]
        if savings, let us = deal.us, us.under > 0 { parts.append("\(us.under)% under the US average") }
        else if savings, let off = deal.off { parts.append("\(off)% off") }
        return parts.joined(separator: ", ")
    }
}

/// "28% under US avg" in a small blue pill: national prices from the BLS, staples only.
struct USAveragePill: View {
    let under: Int
    var body: some View {
        Label("\(under)% under US avg", systemImage: "flag")
            .labelStyle(.titleAndIcon)
            .font(.app(.footnote, .bold))
            .foregroundStyle(Palette.text(.info))
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(Palette.fill(.info), in: Capsule())
            .fixedSize()
    }
}

/// The one savings pill a deal gets: under the US average when there is one, else the
/// store's percent off, else nothing.
struct SavingsPill: View {
    let deal: Deal
    var body: some View {
        if let us = deal.us, us.under > 0 {
            USAveragePill(under: us.under)
        } else if let off = deal.off {
            OffPill(percent: off)
        }
    }
}

/// "55% off" in a small green pill.
struct OffPill: View {
    let percent: Int
    var body: some View {
        Text("\(percent)% off")
            .font(.app(.footnote, .bold))
            .foregroundStyle(Palette.text(.good))
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(Palette.fill(.good), in: Capsule())
            .fixedSize()
    }
}

/// "+" adds a deal to the list; the checkmark takes it back off.
struct AddButton: View {
    @Environment(FeedStore.self) private var store
    @Environment(ListStore.self) private var list
    let deal: Deal
    var body: some View {
        let added = list.contains(deal)
        Button { toggle(deal, added: added, list: list, store: store) } label: {
            Image(systemName: added ? "checkmark" : "plus").fontWeight(.bold)
                .frame(minWidth: 28, minHeight: 28)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .tint(added ? Palette.accent : Palette.ink)
        .frame(minWidth: 44, minHeight: 44)
        .sensoryFeedback(.success, trigger: added)
        .accessibilityLabel(added ? "Remove \(shortName(deal.name)) from your list" : "Add \(shortName(deal.name)) to your list")
    }
}

/// Adds or removes a deal and tells VoiceOver what happened.
@MainActor
func toggle(_ deal: Deal, added: Bool, list: ListStore, store: FeedStore) {
    let name = shortName(deal.name)
    if added {
        list.remove(deal: deal)
        Announce.say("Removed \(name) from your list")
    } else {
        // Something already on the list as another store's deal ("Japanese Yam" at Viet-Wah
        // vs "Japanese Sweet Potato" at T&T): swap this deal in rather than add a second line.
        let same = list.openItems.filter { item in
            guard let id = item.dealID, id != deal.id, let key = deal.key else { return false }
            return store.deal(id)?.key == key
        }
        for item in same { list.remove(item) }
        list.request(name, deal: deal, storeName: store.storeName(deal.store))
        Announce.say(same.isEmpty ? "Added \(name) to your list" : "Swapped in \(name) at \(store.storeName(deal.store))")
    }
}

/// "Fuyu Persimmon (California), Jumbo" -> "Fuyu Persimmon"
/// "Yam - Japanese #1" -> "Japanese Yam"
func shortName(_ name: String) -> String {
    ShortNames.shared.value(for: name) { makeShortName(name) }
}

/// Short names are asked for on every row and, in Search, for every deal on every keystroke,
/// and working one out takes a regular expression. Each name is worked out once.
private final class ShortNames: @unchecked Sendable {
    static let shared = ShortNames()
    private let lock = NSLock()
    private var known: [String: String] = [:]

    func value(for name: String, make: () -> String) -> String {
        lock.lock()
        defer { lock.unlock() }
        if let hit = known[name] { return hit }
        // A few weeks of deals at most; start over rather than grow without end.
        if known.count > 5_000 { known.removeAll(keepingCapacity: true) }
        let made = make()
        known[name] = made
        return made
    }
}

private func makeShortName(_ name: String) -> String {
    var s = String(name.split(whereSeparator: { $0 == "," || $0 == "(" }).first ?? Substring(name))
        .replacingOccurrences(of: #"\s*#\s*\d+\b"#, with: "", options: .regularExpression)
        .trimmingCharacters(in: .whitespaces)
    let parts = s.components(separatedBy: " - ")
    if parts.count == 2, !parts[1].isEmpty { s = parts[1] + " " + parts[0].lowercased() }
    return s.trimmingCharacters(in: .whitespaces)
}

/// One deal: name, store and price details, the price, and the add button. Tapping the row
/// opens the deal; the add button is its own control, so VoiceOver and Voice Control reach both.
/// At the accessibility text sizes the price and button move under the name.
struct DealRow: View {
    @Environment(FeedStore.self) private var store
    @Environment(ListStore.self) private var list
    let deal: Deal
    var showStore = true
    var showWhy = false
    /// "12 people added this", for What people are adding.
    var people: Int? = nil
    /// A short extra line after the details, like "about $3.41/lb" on the season screen.
    var note: String? = nil
    let open: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Space.m) {
            Button(action: open) {
                AdaptiveStack(spacing: Space.m) {
                    VStack(alignment: .leading, spacing: 3) {
                        // Wraps: side by side, "Standout" and "Ends tomorrow" were wider than
                        // the words column and squeezed the price into one character per line.
                        FlowLayout(spacing: 6) {
                            TierBadge(tier: deal.tier)
                            EndsBadge(deal: deal)
                        }
                        Text(deal.name).font(.app(.headline)).foregroundStyle(Palette.ink)
                        meta
                        // The savings pill sits with the words, not under the price: under the
                        // price it made that column as wide as the pill and squeezed names and
                        // the "why" text into a narrow column.
                        if (deal.us?.under ?? 0) > 0 || deal.off != nil {
                            SavingsPill(deal: deal).padding(.top, 2)
                        }
                        if let people { PeopleCount(people).padding(.top, 2) }
                        if showWhy, !deal.why.isEmpty {
                            Text(deal.why).font(.app(.subheadline)).foregroundStyle(Palette.body).padding(.top, 2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // The price never wraps; the words column gives way instead.
                    PriceTag(deal: deal)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenSummary)
            .accessibilityHint("Opens the deal")
            .accessibilityAction(named: list.contains(deal) ? "Remove from list" : "Add to list") {
                toggle(deal, added: list.contains(deal), list: list, store: store)
            }
            // Touch and hold: share the deal without opening it.
            .contextMenu {
                ShareLink(item: deal.shareURL, message: Text(deal.shareText(at: store.storeName(deal.store)))) {
                    Label("Share deal", systemImage: "square.and.arrow.up")
                }
                Button(list.contains(deal) ? "Remove from list" : "Add to list", systemImage: list.contains(deal) ? "minus.circle" : "plus.circle") {
                    toggle(deal, added: list.contains(deal), list: list, store: store)
                }
            }
            AddButton(deal: deal)
        }
        .padding(.vertical, Space.m)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.divider).frame(height: 1) }
    }

    private var metaParts: [String] {
        var parts: [String] = []
        if showStore { parts.append(store.storeName(deal.store)) }
        parts += deal.detail
        if let ends = deal.endsDetail { parts.append(ends) }
        if let note { parts.append(note) }
        return parts
    }

    private var meta: some View {
        Text(metaParts.joined(separator: " · "))
            .font(.app(.subheadline)).foregroundStyle(Palette.muted)
    }

    /// "Standout. Fuyu Persimmon. Lam's, was $2.99, 40% off. 99 cents a pound."
    private var spokenSummary: String {
        var parts: [String] = []
        if deal.tier == .standout { parts.append("Standout") } else if deal.tier == .good { parts.append("Good deal") }
        if let ends = deal.endsBadge { parts.append(ends) }
        parts.append(deal.name)
        parts.append(metaParts.joined(separator: ", "))
        parts.append(deal.spoken)
        if let us = deal.us, us.under > 0 { parts.append("\(us.under)% under the US average") }
        else if let off = deal.off { parts.append("\(off)% off") }
        if showWhy, !deal.why.isEmpty { parts.append(deal.why) }
        if let people { parts.append("\(people) people added this this week") }
        return parts.filter { !$0.isEmpty }.joined(separator: ". ")
    }
}

extension Deal {
    /// Where a shared deal points: its store's page on the site (the site has no page per deal).
    var shareURL: URL { URL(string: "https://seattlegrocery.deals/stores/\(store)/")! }
    /// "Fuyu Persimmon: $1.28/lb at T&T Supermarket, through Thu, Nov 19"
    func shareText(at storeName: String) -> String {
        "\(name): \(text) at \(storeName)" + (ended ? "" : ends.map { ", through \(Dates.short($0))" } ?? "")
    }
}

/// "Ends today", "Ends tomorrow" or "Ended" on a row, so nobody adds a deal that's about to go.
/// Red for the last two days, gray once it's over. Nothing for deals with time left (the row's
/// details say "Through Sat" instead).
struct EndsBadge: View {
    let deal: Deal
    var body: some View {
        if let text = deal.endsBadge {
            Badge(text, tone: text == "Ended" ? .neutral : .bad, compact: true) { Image(systemName: "clock").imageScale(.small) }
        }
    }
}

/// The deal sheet: big price, how it compares, the same item elsewhere, the store. Opens at half
/// height; Add to list and Watch price stay pinned at the bottom.
struct DealDetail: View {
    @Environment(FeedStore.self) private var store
    @Environment(ListStore.self) private var list
    @Environment(AlertsStore.self) private var alerts
    @Environment(\.dismiss) private var dismiss
    @State private var priming = false
    @State private var scrolled = false
    @State private var reporting = false
    /// Half height to start. For simulator screenshots, -dealDetent large opens it full height.
    @State private var detent: PresentationDetent = DebugArgs.value("-dealDetent") == "large" ? .large : .medium
    let deal: Deal
    var openStore: ((String) -> Void)? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.m) {
                    TierBadge(tier: deal.tier, compact: false)
                    Text(deal.name).font(.app(.title, .bold)).foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(([store.storeName(deal.store)] + deal.detail + (deal.ends.map { ["through \(Dates.short($0))"] } ?? [])).joined(separator: " · "))
                        .font(.app(.subheadline)).foregroundStyle(Palette.muted)
                    HStack(alignment: .bottom) {
                        PriceTag(deal: deal, size: 44, relativeTo: .largeTitle, leading: true)
                        Spacer()
                    }
                    .padding(.top, Space.xs)
                    comparisons
                    if !deal.why.isEmpty { Text(deal.why).font(.app(.body)).foregroundStyle(Palette.body) }
                    if let notes = deal.notes { Text(notes).font(.app(.subheadline)).foregroundStyle(Palette.muted) }

                    HStack(spacing: Space.s) {
                        if let openStore {
                            Button { dismiss(); openStore(deal.store) } label: {
                                Label("More at \(store.storeName(deal.store))", systemImage: "storefront")
                                    .font(.app(.subheadline, .semibold)).frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.glass)
                        }
                        ShareLink(item: deal.shareURL, message: Text(deal.shareText(at: store.storeName(deal.store)))) {
                            Label("Share", systemImage: "square.and.arrow.up").font(.app(.subheadline, .semibold)).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.glass)
                    }
                    Button { reporting = true } label: {
                        Label("Report a wrong price", systemImage: "exclamationmark.bubble")
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                        .font(.app(.subheadline, .semibold))
                        .accessibilityHint("Opens a form to tell us this deal is wrong")

                    // Swipe the sheet up: what to cook with it (the recipe search's ideas).
                    if let shelf = store.recipeShelf(for: deal.key, from: "deal") {
                        RecipeIdeas(shelf: shelf)
                    }

                    let others = store.alsoOnSale(deal)
                    if !others.isEmpty {
                        SectionHeading(title: "Also on sale")
                        ForEach(others) { o in
                            AdaptiveStack(spacing: Space.xs) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(store.storeName(o.store)).font(.app(.callout, .semibold)).foregroundStyle(Palette.ink)
                                    Text(o.name).font(.app(.subheadline)).foregroundStyle(Palette.muted).lineLimitUnlessLarge(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Text(o.unit_price ?? o.text).font(.app(.callout, .bold)).foregroundStyle(Palette.ink).monospacedDigit()
                            }
                            .padding(.vertical, Space.s)
                            .overlay(alignment: .bottom) { Rectangle().fill(Palette.divider).frame(height: 1) }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .padding(20)
            }
            .background(Palette.ground)
            // Once the big name scrolls up under the close button, the name moves into the
            // bar and the hard scroll edge keeps the two from overlapping (the Oct 28 clip).
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 56 } action: { _, now in
                withAnimation(.snappy) { scrolled = now }
            }
            .navigationTitle(scrolled ? shortName(deal.name) : "")
            .navigationBarTitleDisplayMode(.inline)
            .scrollEdgeEffectStyle(.hard, for: .top)
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .safeAreaBar(edge: .bottom, spacing: 0) { actions }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationBackground(Palette.ground)
        .asksWhereListLives(inDealSheet: true)
        .onAppear { DealsRouter.shared.openDealSheets += 1 }
        .onDisappear { DealsRouter.shared.openDealSheets = max(0, DealsRouter.shared.openDealSheets - 1) }
        .sheet(isPresented: $priming) {
            AlertPrimer(deal: deal) { allowed in
                priming = false
                if allowed { startWatching() }
            }
        }
        .sheet(isPresented: $reporting) { ContactView(kind: .price, deal: deal, from: "deal").environment(store) }
        .onAppear { Analytics.track("Viewed Deal", Analytics.deal(deal)) }
    }

    /// How this price compares: the US average first, then lowest listed, then the store's own.
    @ViewBuilder private var comparisons: some View {
        let us = deal.us.flatMap { $0.under > 0 ? $0 : nil }
        if us != nil || deal.lowest == true || deal.regular != nil || deal.off != nil {
            VStack(alignment: .leading, spacing: Space.s) {
                if let us {
                    Label {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(us.under)% under the US average").font(.app(.callout, .bold)).foregroundStyle(Palette.ink)
                            Text("US average \(us.avg)\(us.period.map { ", \(Dates.month($0))" } ?? ""). National prices, so roughly.")
                                .font(.app(.footnote)).foregroundStyle(Palette.muted)
                        }
                    } icon: { Image(systemName: "flag.fill").foregroundStyle(Palette.mark(.info)) }
                }
                if deal.lowest == true {
                    Label("Lowest we've listed", systemImage: "arrow.down.circle.fill")
                        .font(.app(.callout, .semibold)).foregroundStyle(Palette.ink)
                        .symbolRenderingMode(.hierarchical)
                }
                if deal.regular != nil || deal.off != nil {
                    HStack(spacing: Space.s) {
                        if let regular = deal.regular { Text("Regular \(regular)").font(.app(.footnote)).foregroundStyle(Palette.muted) }
                        if let off = deal.off { OffPill(percent: off) }
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var actions: some View {
        let added = list.contains(deal)
        let w = alerts.watching(deal)
        return HStack(spacing: Space.s) {
            Button { toggle(deal, added: added, list: list, store: store) } label: {
                Label(added ? "On your list" : "Add to list", systemImage: added ? "checkmark" : "plus")
                    .font(.app(.headline)).frame(maxWidth: .infinity, minHeight: 44)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.glassProminent)
            .sensoryFeedback(.success, trigger: added)
            .accessibilityHint(added ? "Removes it from your list" : "")
            if unitValue(deal) != nil {
                Button {
                    if let w {
                        alerts.unwatch(w)
                        Announce.say("Stopped watching the price")
                    } else {
                        Task {
                            if await alerts.needsAsking() { priming = true } else { startWatching() }
                        }
                    }
                } label: {
                    Label(w == nil ? "Watch price" : "Watching", systemImage: w == nil ? "bell" : "bell.fill")
                        .font(.app(.headline)).frame(maxWidth: .infinity, minHeight: 44)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.glass)
                .accessibilityHint(w.map { "Alerts you under \($0.label). Tap to stop." } ?? "Alerts you if it gets cheaper")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, Space.s)
        .padding(.bottom, Space.xs)
    }

    private func startWatching() {
        Task {
            _ = await alerts.allow()
            alerts.watch(deal, week: store.feed?.week)
            Announce.say("Watching the price")
        }
    }
}

/// A row of recipe ideas (a `RecipeShelf`): cards to swipe through, each a recipe's photo, name
/// and site, opening the recipe on its own site in Safari. Six at a time; "Something
/// else" shows the next six, round and round. When the shelf has a link to the rest, the last
/// card opens the recipe search. At the largest text sizes it's a plain list with no photos,
/// so names aren't cut short. Used on the deal sheet, the season screen, a store's page and
/// the list.
struct RecipeIdeas: View {
    let shelf: RecipeShelf
    /// Extra room on each side when the row should run to the screen edges.
    var bleed: CGFloat = 20
    /// False inside a List, which already gives its rows a heading.
    var heading = true
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var page = 0
    // Recipes open in Safari itself, not an in-app viewer: a viewer that can browse anywhere is
    // "unrestricted web access" on Apple's age rating, which would lift the app above 4+.
    @Environment(\.openURL) private var openURL

    static let pageSize = 6
    private static let cardWidth: CGFloat = 168

    private var pages: Int { max(1, (shelf.ideas.count + Self.pageSize - 1) / Self.pageSize) }
    private var shown: ArraySlice<RecipeFeed.Idea> {
        let start = min(page, pages - 1) * Self.pageSize
        return shelf.ideas[start..<min(start + Self.pageSize, shelf.ideas.count)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if heading { SectionHeading(title: shelf.title, note: shelf.note) }
            if textSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { n, idea in row(idea, n) }
                    if shelf.more != nil { moreRow }
                }
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: Space.m) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { n, idea in card(idea, n) }
                        if shelf.more != nil { moreCard }
                    }
                    .padding(.horizontal, bleed)
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
                .padding(.horizontal, -bleed)
                // A new page starts back at the first card.
                .id(page)
                .transition(.opacity)
            }
            AdaptiveStack(spacing: Space.xs) {
                Text("Each one opens on the cook's own site.")
                    .font(.app(.footnote)).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if pages > 1 { somethingElse }
            }
        }
    }

    private var somethingElse: some View {
        Button {
            withAnimation(.snappy(duration: 0.25)) { page = (page + 1) % pages }
            track("Shuffled Recipe Ideas", ["page": page + 1])
            Announce.say("\(shown.count) more ideas")
        } label: {
            Label("Something else", systemImage: "arrow.triangle.2.circlepath")
                .font(.app(.subheadline, .semibold)).frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.accent)
        .accessibilityHint("Shows other recipe ideas")
    }

    private func track(_ event: String, _ props: [String: Any] = [:]) {
        var all: [String: Any] = ["from": shelf.from]
        if let key = shelf.key { all["key"] = key }
        if let store = shelf.store { all["store"] = store }
        Analytics.track(event, all.merging(props) { _, new in new })
    }

    private func open(_ idea: RecipeFeed.Idea, _ n: Int) {
        guard let url = idea.link else { return }
        track("Opened Recipe", ["site": idea.site, "position": page * Self.pageSize + n + 1, "page": page + 1])
        openURL(url)
    }

    private func openMore() {
        guard let url = shelf.more else { return }
        track("Opened Recipe Search")
        openURL(url)
    }

    private func card(_ idea: RecipeFeed.Idea, _ n: Int) -> some View {
        Button { open(idea, n) } label: {
            VStack(alignment: .leading, spacing: Space.xs) {
                photo(idea)
                Text(idea.name).font(.app(.subheadline, .semibold)).foregroundStyle(Palette.ink)
                    .lineLimit(3).multilineTextAlignment(.leading)
                if let uses = idea.usesLine {
                    Text(uses).font(.app(.footnote)).foregroundStyle(Palette.body)
                        .lineLimit(2).multilineTextAlignment(.leading)
                }
                Text(byline(idea)).font(.app(.footnote)).foregroundStyle(Palette.muted)
                    .lineLimit(2).multilineTextAlignment(.leading)
            }
            .frame(width: Self.cardWidth, alignment: .topLeading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(idea.spoken)
        .accessibilityHint("Opens the recipe on \(idea.site)")
        .accessibilityAddTraits(.isLink)
    }

    /// The recipe's own photo from its own site, 4 by 3. No photo, or one that won't load,
    /// leaves the plain panel with a fork and knife.
    private func photo(_ idea: RecipeFeed.Idea) -> some View {
        Rectangle().fill(Palette.surface)
            .frame(width: Self.cardWidth, height: Self.cardWidth * 0.75)
            .overlay {
                AsyncImage(url: idea.photo) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Image(systemName: "fork.knife").font(.app(.title2)).foregroundStyle(Palette.muted)
                    }
                }
            }
            .clipShape(.rect(cornerRadius: Radius.medium))
            .overlay { RoundedRectangle(cornerRadius: Radius.medium).strokeBorder(Palette.line, lineWidth: 1) }
            .accessibilityHidden(true)
    }

    private func byline(_ idea: RecipeFeed.Idea) -> String {
        idea.minutes.map { "\(idea.site), \($0) min" } ?? idea.site
    }

    private var moreCard: some View {
        Button { openMore() } label: {
            VStack(spacing: Space.s) {
                Image(systemName: "magnifyingglass").font(.app(.title2))
                Text(moreLabel).font(.app(.subheadline, .semibold)).multilineTextAlignment(.center)
            }
            .foregroundStyle(Palette.accent)
            .padding(Space.s)
            .frame(width: Self.cardWidth, height: Self.cardWidth * 0.75)
            .overlay { RoundedRectangle(cornerRadius: Radius.medium).strokeBorder(Palette.line, lineWidth: 1) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the recipe search")
        .accessibilityAddTraits(.isLink)
    }

    private var moreLabel: String {
        shelf.total > shelf.ideas.count ? "See all \(shelf.total) recipes" : "Search more recipes"
    }

    // The large-text version: one recipe a line, name over site.
    private func row(_ idea: RecipeFeed.Idea, _ n: Int) -> some View {
        Button { open(idea, n) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(idea.name).font(.app(.callout, .semibold)).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                if let uses = idea.usesLine {
                    Text(uses).font(.app(.subheadline)).foregroundStyle(Palette.body).multilineTextAlignment(.leading)
                }
                Text(byline(idea)).font(.app(.subheadline)).foregroundStyle(Palette.muted).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.vertical, Space.s)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.divider).frame(height: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(idea.spoken)
        .accessibilityHint("Opens the recipe on \(idea.site)")
        .accessibilityAddTraits(.isLink)
    }

    private var moreRow: some View {
        Button { openMore() } label: {
            Label(moreLabel, systemImage: "magnifyingglass")
                .font(.app(.callout, .semibold)).foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the recipe search")
        .accessibilityAddTraits(.isLink)
    }
}

/// Before the system asks about notifications: what an alert will look like, and a way out.
struct AlertPrimer: View {
    let deal: Deal
    let done: (Bool) -> Void
    @Environment(FeedStore.self) private var store

    var body: some View {
        VStack(spacing: Space.l) {
            Buddy(.crow, mood: .happy, size: 72).hiddenWhenTextIsLarge()
            Text("Get a nudge when it drops").font(.app(.title2, .bold)).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
            // A sample of the alert, styled like a notification.
            HStack(alignment: .top, spacing: Space.m) {
                Image(systemName: "bell.badge.fill").font(.app(.title3)).foregroundStyle(Palette.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Price drop: \(shortName(deal.name))").font(.app(.subheadline, .bold)).foregroundStyle(Palette.ink)
                    Text("Now cheaper than \(deal.text) at \(store.storeName(deal.store)).").font(.app(.subheadline)).foregroundStyle(Palette.body)
                }
                Spacer(minLength: 0)
            }
            .padding(Space.m)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.large))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Example alert: price drop on \(shortName(deal.name))")
            Text("Only for prices you watch, new deals from your stores, and sales ending on your list. Change it anytime in Settings.")
                .font(.app(.footnote)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
            VStack(spacing: Space.s) {
                Button { done(true) } label: { Text("Turn on alerts").font(.app(.headline)).frame(maxWidth: .infinity, minHeight: 44) }
                    .buttonStyle(.glassProminent)
                Button("Maybe later") { done(false) }.font(.app(.headline)).frame(minHeight: 44).tint(Palette.muted)
            }
        }
        .padding(Space.xl)
        .presentationDetents([.medium, .large])
    }
}
