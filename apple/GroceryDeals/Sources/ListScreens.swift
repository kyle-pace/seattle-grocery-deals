import EventKit
import SwiftUI

// MARK: List

struct ListView: View {
    @Environment(FeedStore.self) private var store
    @Environment(ListStore.self) private var list
    @State private var newItem = ""
    @State private var selected: Deal?
    @State private var choosing = false
    @State private var pickerPrompt = "list_tab"
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var celebrate = false
    @State private var matches = DealMatches()
    @State private var trips = TripPlans()
    @State private var editingStores = false
    @FocusState private var typing: Bool
    @AppStorage("sgd.list.byStore") private var byStore = false
    /// Plan my trip: minimized to one line, and the store someone chose to shop at ("" for none).
    @AppStorage("sgd.list.tripCollapsed") private var tripCollapsed = false
    @AppStorage("sgd.list.tripStore") private var tripStoreID = ""
    let openStore: (String) -> Void

    var body: some View {
        NavigationStack {
            List {
                if MessageStore.shared.card(for: "list") != nil {
                    MessageCard(place: "list")
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
                        .listRowBackground(Color.clear)
                }
                // Where the list lives, as a line you can tap to change it (it was only in the
                // menu, and Kyle couldn't find it, 2026-12-13).
                Section {
                    Button { pickReminders(prompt: "list_header") } label: {
                        // The list's name is the title above, so this line says only where it lives.
                        let layout = dynamicTypeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xs))
                            : AnyLayout(HStackLayout(spacing: Space.m))
                        layout {
                            Label(list.usesReminders ? "Synced with Reminders" : "Kept in this app",
                                  systemImage: list.usesReminders ? "checklist" : deviceSymbol)
                                .font(.app(.subheadline, .semibold)).foregroundStyle(Palette.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(list.usesReminders ? "Change list" : "Use Reminders")
                                .font(.app(.subheadline, .semibold)).foregroundStyle(Palette.accent)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(list.usesReminders ? "Synced with the Reminders list \(list.title)" : "List kept in this app")
                    .accessibilityHint(list.usesReminders ? "Choose a different Reminders list" : "Keep the list in Reminders instead")
                }
                .listRowBackground(Palette.surface)

                // Plan my trip: which one store has the most of this list on sale. Worth showing
                // from two things to get; it can be minimized to a line.
                if let plan = tripPlan {
                    Section {
                        TripCard(plan: plan, collapsed: $tripCollapsed, shoppingAt: tripStore(in: plan)?.store.id,
                                 shop: { shop(at: $0, in: plan) }, changeStores: { editingStores = true }, openStore: openStore)
                    }
                    .listRowBackground(Palette.surface)
                }
                ForEach(duplicates, id: \.key) { d in
                    Section {
                        VStack(alignment: .leading, spacing: Space.s) {
                            Text("\(d.title) is on here \(d.items.count) times")
                                .font(.app(.headline)).foregroundStyle(Palette.ink)
                            Text(d.items.map(\.text).joined(separator: ", "))
                                .font(.app(.subheadline)).foregroundStyle(Palette.muted)
                            Button("Keep the cheapest") { keepCheapest(d.items) }
                                .font(.app(.headline)).buttonStyle(.glass).frame(minHeight: 44)
                        }
                        .padding(.vertical, Space.xs)
                    }
                    .listRowBackground(Palette.surface)
                }

                if list.items.isEmpty {
                    Section {
                        EmptyState(.crow, mood: .sleepy, title: Lines.emptyListTitle, message: Lines.emptyListDetail)
                    }
                    .listRowBackground(Color.clear)
                } else if byStore {
                    ForEach(groups, id: \.title) { g in
                        Section {
                            ForEach(g.items) { item in
                                row(item).swipeActions { Button("Remove", role: .destructive) { list.remove(item) } }
                            }
                        } header: {
                            SectionHeader(g.title, trailing: "\(g.items.filter(\.done).count) of \(g.items.count)")
                        }
                        .listRowBackground(Palette.surface)
                    }
                } else {
                    Section {
                        ForEach(list.items) { item in
                            row(item).swipeActions { Button("Remove", role: .destructive) { list.remove(item) } }
                        }
                    }
                    .listRowBackground(Palette.surface)
                }

                // Recipes that use two or more things on the list that are on sale, asked of
                // recipe search only when the person taps (ListRecipes, below).
                let ids = store.recipeIDs(for: list.openItems.compactMap { deal(for: $0) })
                if ids.count >= 2 {
                    Section { ListRecipes(ids: ids) }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                }

            }
            .scrollContentBackground(.hidden)
            // iPad: a list-width column, not rows across the whole screen.
            .readableColumn()
            .background(Palette.ground)
            .navigationTitle(list.title)
            .navigationSubtitle(([list.usesReminders ? "Synced with Reminders" : "In this app"]
                + (list.items.isEmpty ? [] : ["\(list.openItems.count) to get", "\(onSale) on sale"])).joined(separator: " · "))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    // Grouping and where the list lives, in one menu (they were a row at the top
                    // and a row at the bottom of the list).
                    Menu("List options", systemImage: "line.3.horizontal.decrease") {
                        Picker("Group", selection: $byStore) {
                            Label("In the order added", systemImage: "list.bullet").tag(false)
                            Label("By store", systemImage: "storefront").tag(true)
                        }
                        Section("Where it lives") {
                            Button(list.usesReminders ? "Change Reminders list" : "Use a Reminders list", systemImage: "checklist") { pickReminders(prompt: "list_tab") }
                            if list.usesReminders {
                                Button("Keep it in this app instead", systemImage: "iphone") { list.useApp(prompt: "list_tab") }
                            }
                        }
                    }
                }
            }
            .safeAreaBar(edge: .bottom, spacing: 0) { addBar }
            .settingsButton()
            .celebration($celebrate, style: .paper, message: Lines.tripDone(list.items.count))
            .onChange(of: list.openItems.count) { old, now in
                if old > 0 && now == 0 && !list.items.isEmpty { celebrate = true }
            }
            .refreshable { list.reload() }
            // Simulator screenshots: -listSample "napa cabbage,tofu" fills an empty in-app list.
            .task {
                guard let sample = DebugArgs.value("-listSample"), list.items.isEmpty else { return }
                if !list.usesReminders { list.useApp(prompt: "debug") }
                for text in sample.split(separator: ",") { list.request(String(text).trimmingCharacters(in: .whitespaces)) }
            }
            .sheet(item: $selected) { DealDetail(deal: $0, openStore: openStore) }
            .sheet(isPresented: $choosing) { RemindersPicker(prompt: pickerPrompt) }
            .sheet(isPresented: $editingStores) { YourStoresSheet() }
        }
    }

    // MARK: plan my trip

    private var feedVersion: String {
        "\(store.feed?.week ?? "")|\(store.feed?.updated ?? "")|\(store.vegetarianOnly)|\(store.hideEndingToday)|\(store.items.count)"
    }

    /// The plan for the open items, or nil when there's too little to plan (under two things to
    /// get, or no deals loaded). Worked out once per change to the list, the deals or Your stores.
    private var tripPlan: TripPlan? {
        let asks = list.openItems.map(\.text)
        guard store.feed != nil, asks.count >= 2 else { return nil }
        let version = "\(feedVersion)|\(store.favoriteStores.sorted().joined(separator: ","))|\(asks.joined(separator: "\n"))"
        let plan = trips.plan(version: version) { store.planTrip(asks) }
        return plan.asks.count >= 2 ? plan : nil
    }

    /// The store someone chose to shop at, while it's still one of the stores compared.
    private func tripStore(in plan: TripPlan) -> TripPlan.StorePlan? {
        guard !tripStoreID.isEmpty else { return nil }
        return (plan.stores + [plan.elsewhere].compactMap { $0 }).first { $0.store.id == tripStoreID }
    }

    private func shop(at id: String?, in plan: TripPlan) {
        withAnimation(.snappy) { tripStoreID = id ?? "" }
        let chosen = tripStore(in: plan)
        Analytics.track("Changed Trip Store", ["store": id ?? "", "covers": chosen?.covers ?? 0, "items": plan.asks.count])
        Announce.say(chosen.map { "Showing \($0.store.name)'s prices" } ?? "Showing the best price at any store")
    }

    /// An "Add an item" field that's always there at the bottom, like Reminders' New Reminder,
    /// instead of a floating + over the glass tab bar. Stays focused so several go on in a row.
    private var addBar: some View {
        HStack(spacing: Space.s) {
            Image(systemName: "plus.circle.fill").font(.app(.title3)).foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            TextField("Add an item, like bok choy", text: $newItem)
                .font(.app(.body)).submitLabel(.done).onSubmit(add)
                .focused($typing)
            if !newItem.trimmingCharacters(in: .whitespaces).isEmpty {
                Button("Add", action: add)
                    .font(.app(.headline)).buttonStyle(.glassProminent)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.leading, Space.m).padding(.trailing, Space.xs)
        .frame(minHeight: 50)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal, Space.l)
        // iPad: as wide as the list's column, not the whole screen.
        .pageWidth(Wide.list)
        .padding(.bottom, Space.s)
        .animation(.snappy, value: newItem.isEmpty)
        .sensoryFeedback(.increase, trigger: list.items.count)
        // The Add to List control and the list widget's + land here with the keyboard up. The
        // tab switch comes first, so wait a beat for the field to be on screen.
        .task(id: DealsRouter.shared.addRequest) {
            guard DealsRouter.shared.addRequest > 0 else { return }
            try? await Task.sleep(for: .milliseconds(400))
            typing = true
        }
    }

    /// Open items that are the same thing (same item key) from different stores' deals.
    private var duplicates: [(key: String, title: String, items: [ListStore.Item])] {
        var order: [String] = []
        var byKey: [String: [ListStore.Item]] = [:]
        for item in list.openItems {
            guard let id = item.dealID, let key = store.deal(id)?.key else { continue }
            if byKey[key] == nil { order.append(key) }
            byKey[key, default: []].append(item)
        }
        return order.compactMap { key in
            guard let items = byKey[key], items.count > 1 else { return nil }
            let title = key.replacingOccurrences(of: "-", with: " ")
            return (key, title.prefix(1).uppercased() + title.dropFirst(), items)
        }
    }

    /// Keeps the line whose deal is cheapest (by unit price when there is one) and removes the rest.
    private func keepCheapest(_ items: [ListStore.Item]) {
        func cost(_ item: ListStore.Item) -> Double {
            guard let d = deal(for: item) else { return .infinity }
            if let u = d.unit_price, let r = u.range(of: #"\d+(\.\d+)?"#, options: .regularExpression), let v = Double(u[r]) { return v }
            return d.price
        }
        guard let keep = items.min(by: { cost($0) < cost($1) }) else { return }
        withAnimation { for item in items where item.id != keep.id { list.remove(item) } }
        Announce.say("Kept \(keep.text)")
    }

    private var onSale: Int { list.openItems.filter { deal(for: $0) != nil }.count }

    /// The list by store: each item under the store whose deal it matches, the rest under "Anywhere".
    private var groups: [(title: String, items: [ListStore.Item])] {
        var order: [String] = []
        var byTitle: [String: [ListStore.Item]] = [:]
        for item in list.items {
            let title = deal(for: item).map { store.storeName($0.store) } ?? "Anywhere"
            if byTitle[title] == nil { order.append(title) }
            byTitle[title, default: []].append(item)
        }
        order.sort { a, b in a == "Anywhere" ? false : b == "Anywhere" ? true : a < b }
        return order.map { ($0, byTitle[$0]!) }
    }

    private func deal(for item: ListStore.Item) -> Deal? {
        if let id = item.dealID, let d = store.deal(id) { return d }
        // Shopping at one store: a typed item shows that store's deal for it, or none, instead
        // of the best deal anywhere. (A line added from a deal keeps its own deal.)
        if !item.done, let plan = tripPlan, let chosen = tripStore(in: plan) {
            let asked = item.text.trimmingCharacters(in: .whitespaces).lowercased()
            return chosen.picks.first { $0.asked.lowercased() == asked }?.deal
        }
        return matches.deal(item.text, version: feedVersion) { store.items }
    }

    private func row(_ item: ListStore.Item) -> some View {
        let d = item.done ? nil : deal(for: item)
        return HStack(spacing: Space.m) {
            Button {
                list.toggle(item)
                Announce.say(item.done ? "\(item.text), not done" : "\(item.text), done")
            } label: {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.app(.title2)).foregroundStyle(item.done ? Palette.accent : Palette.muted)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.text)
            .accessibilityValue(item.done ? "Done" : "Not done")
            .accessibilityHint(item.done ? "Marks it not done" : "Marks it done")
            AdaptiveStack(spacing: Space.xs) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.text).font(.app(.headline)).strikethrough(item.done).foregroundStyle(item.done ? Palette.muted : Palette.ink)
                    if let d { Text("\(store.storeName(d.store)) · \(d.name)").font(.app(.subheadline)).foregroundStyle(Palette.muted).lineLimitUnlessLarge(1) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let d { PriceTag(deal: d, size: 20, relativeTo: .title3).layoutPriority(1) }
            }
            .contentShape(Rectangle())
            .onTapGesture { if let d { selected = d } }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(d == nil ? [] : .isButton)
            .accessibilityHint(d == nil ? "" : "Opens the deal")
        }
    }

    private func add() {
        let t = newItem.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        list.request(t)
        newItem = ""
        typing = true
    }

    private func pickReminders(prompt: String) {
        pickerPrompt = prompt
        Task { if await list.loadRemindersLists() { choosing = true } else { list.lastError = list.lastError ?? "Allow Reminders access in Settings > Deals." } }
    }
}

/// Pick which Reminders list holds the grocery list.
struct RemindersPicker: View {
    @Environment(ListStore.self) private var list
    @Environment(\.dismiss) private var dismiss
    let prompt: String

    var body: some View {
        NavigationStack {
            List(list.remindersLists, id: \.calendarIdentifier) { cal in
                Button {
                    list.use(cal, prompt: prompt)
                    list.finishPendingAdd()
                    dismiss()
                } label: {
                    HStack {
                        Circle().fill(Color(cgColor: cal.cgColor)).frame(width: 14, height: 14).accessibilityHidden(true)
                        Text(cal.title).font(.app(.headline)).foregroundStyle(Palette.ink)
                    }
                }
            }
            .navigationTitle("Which Reminders list?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { list.pendingAdd = nil; dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: Settings

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AlertsStore.self) private var alerts
    @Environment(FeedStore.self) private var store
    @State private var share = Analytics.isOn
    @State private var replayingTour = false
    @State private var copiedAddress = false
    @State private var tipping = false
    @State private var contacting: ContactKind?
    @Environment(ListStore.self) private var list
    @State private var choosingList = false
    @State private var remindersRefused = false

    private var syncTitle: String {
        switch ListSync.shared.status {
        case .on: "Syncing with iCloud"
        case .off: "Not syncing"
        case .problem: "Sync paused"
        }
    }
    private var syncDetail: String {
        switch ListSync.shared.status {
        case .on: "Your stores, filters, price watches and the list in this app stay the same on your iPhone and iPad, through your own iCloud. Alerts are set on each device."
        case .off(let why), .problem(let why): why
        }
    }

    /// The page about the MCP server, and the server's own address (config/site.json's mcp_url).
    private static let assistantsPage = URL(string: "https://seattlegrocery.deals/mcp/")!
    private static let assistantsAddress = "https://mcp.seattlegrocery.deals"
    /// The site's help and privacy pages, also the App Store listing's support and privacy links.
    private static let supportPage = URL(string: "https://seattlegrocery.deals/support/")!
    private static let privacyPage = URL(string: "https://seattlegrocery.deals/privacy/")!
    /// The address with Your stores on it (`?stores=uwajimaya,pcc`), so an assistant ranks
    /// those first without being told. The server keeps nothing: the address carries them.
    private var assistantsAddress: String {
        let ids = store.favoriteStores.sorted()
        return ids.isEmpty ? Self.assistantsAddress : "\(Self.assistantsAddress)/?stores=\(ids.joined(separator: ","))"
    }

    var body: some View {
        @Bindable var alerts = alerts
        NavigationStack {
            ScrollViewReader { proxy in
            Form {
                // One Group so every row takes the app's harbor-blue surface. Without it the
                // rows are the system's neutral gray, which looks muddy on the blue ground.
                Group {
                // Feedback, and tips too (the same sheet as the heart in the top bar), so both
                // can be found here as well as from the heart (2026-11-15).
                Section {
                    // "Get in touch" (Contact.swift): the website's contact form, filed in the
                    // help desk. Two rows in plain words, as Recipe Aha's Settings has them.
                    Button { contacting = .feedback } label: {
                        HStack(spacing: Space.m) {
                            labeled("Send feedback", "Tell me what's working, what isn't, or which store to add next")
                                .foregroundStyle(Palette.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "envelope").foregroundStyle(Palette.accent).accessibilityHidden(true)
                        }
                    }
                    Button { contacting = .broken } label: {
                        HStack(spacing: Space.m) {
                            labeled("Report a problem", "A bug, a wrong price, or something else not working")
                                .foregroundStyle(Palette.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "exclamationmark.bubble").foregroundStyle(Palette.accent).accessibilityHidden(true)
                        }
                    }
                    Button {
                        tipping = true
                        Analytics.track("Opened Tips", ["from": "settings"])
                    } label: {
                        HStack(spacing: Space.m) {
                            labeled("Leave a tip", "Grocery Deals is free. Tips help keep it that way, and don't unlock anything")
                                .foregroundStyle(Palette.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "heart").foregroundStyle(Palette.accent).accessibilityHidden(true)
                        }
                    }
                } header: { Text("Feedback and tips") }

                Section {
                    Toggle(isOn: Binding(get: { alerts.friday }, set: { on in Task { let ok = on ? await alerts.allow() : true; if ok { alerts.friday = on } } })) {
                        if PushStore.shared.available {
                            labeled("New deals are in", "As soon as one of your stores posts a new flyer")
                        } else {
                            labeled("New deals reminder", "A weekly nudge to see what's new")
                        }
                    }
                    Toggle(isOn: Binding(get: { alerts.endingSoon }, set: { on in Task { let ok = on ? await alerts.allow() : true; if ok { alerts.endingSoon = on } } })) {
                        labeled("Ending soon", "The day before a list item's sale ends")
                    }
                } header: { Text("Notify me") }
                .tint(Palette.accent)
                .id("alerts")

                Section {
                    if alerts.watches.isEmpty {
                        Text("Open any deal and tap \"Watch price\". You'll get an alert when it's cheaper than it is now.")
                            .font(.app(.subheadline)).foregroundStyle(Palette.muted)
                    }
                    ForEach(alerts.watches) { w in
                        let hit = store.feed.flatMap { alerts.hit(w, in: $0.items) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(w.name).font(.app(.headline))
                            Text("Under \(w.label)" + (hit.map { " · now \($0.text) at \(store.storeName($0.store))" } ?? " · not yet"))
                                .font(.app(.subheadline)).foregroundStyle(hit == nil ? Palette.muted : Palette.text(.good))
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAction(named: "Stop watching") { alerts.unwatch(w) }
                        .swipeActions { Button("Stop watching", role: .destructive) { alerts.unwatch(w) } }
                    }
                } header: { Text("Price watches") } footer: {
                    Text("Watches are checked on your phone each time the deals update, so your prices stay with you.")
                }

                // Where the list lives, also in the List tab's menu and on the line at the top of
                // the list (2026-12-13: Kyle couldn't find how to change it).
                Section {
                    labeled(list.usesReminders ? "Reminders: \(list.title)" : "In this app",
                            list.usesReminders ? "Things you add here show up in that Reminders list, and the other way around"
                                               : "Or keep it in a Reminders list, to share it or ask Siri to add to it")
                        .foregroundStyle(Palette.ink)
                        .accessibilityElement(children: .combine)
                    Button(list.usesReminders ? "Change Reminders list" : "Use a Reminders list", systemImage: "checklist") {
                        Task {
                            if await list.loadRemindersLists() { remindersRefused = false; choosingList = true }
                            else { remindersRefused = true }
                        }
                    }
                    .font(.app(.headline))
                    .frame(minHeight: 44)
                    if list.usesReminders {
                        Button("Keep it in this app instead", systemImage: deviceSymbol) { list.useApp(prompt: "settings") }
                            .font(.app(.headline))
                            .frame(minHeight: 44)
                    }
                    if remindersRefused {
                        Text("Grocery Deals can't see your Reminders. Allow it in the Settings app, under Apps, then Grocery Deals.")
                            .font(.app(.subheadline)).foregroundStyle(Palette.text(.warn))
                    }
                } header: { Text("Your list") }
                .id("list")

                Section {
                    NavigationLink {
                        YourStoresPicker()
                    } label: {
                        LabeledContent("Your stores", value: store.favoriteStores.isEmpty ? "None yet" : "\(store.favoriteStores.count)")
                            .font(.app(.headline))
                    }
                    Toggle(isOn: Binding(get: { store.vegetarianOnly }, set: { store.vegetarianOnly = $0 })) {
                        labeled("Vegetarian deals only", "Hides meat and seafood everywhere in the app")
                    }
                    .tint(Palette.mark(.good))   // the leaf's green, whatever the app's accent
                    Toggle(isOn: Binding(get: { store.hideEndingToday }, set: { store.hideEndingToday = $0 })) {
                        labeled("Hide deals ending today", "So you only see sales you can still get to")
                    }
                } header: { Text("Shopping") } footer: {
                    Text("Your stores come first on This week, Aisles and Stores. Every store still shows.")
                }

                Section {
                    AppearanceSettings()
                } header: { Text("Display") }
                .tint(Palette.accent)

                Section {
                    Toggle(isOn: $share) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Share anonymous usage").font(.app(.headline))
                            Text("Which screens and features get used, to improve the app. No name, no IP address, never your list.")
                                .font(.app(.subheadline)).foregroundStyle(Palette.muted)
                        }
                    }
                    .tint(Palette.accent)
                    .onChange(of: share) { _, on in Analytics.setSharing(on) }
                } header: { Text("Privacy") }

                // iCloud sync (CloudSettings.swift, ListSync.swift): nothing to turn on, so this
                // only says what syncs, or why it can't.
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(syncTitle).font(.app(.headline))
                            Text(syncDetail).font(.app(.subheadline)).foregroundStyle(Palette.muted)
                        }
                    } icon: {
                        Image(systemName: ListSync.shared.status == .on ? "checkmark.icloud" : "icloud.slash")
                            .foregroundStyle(ListSync.shared.status == .on ? Palette.accent : Palette.muted)
                    }
                    .accessibilityElement(children: .combine)
                } header: { Text("Your devices") }
                .id("devices")

                // The site's MCP server (mcp/ in the repo): any AI assistant can look up the same
                // public deals. The page has the "Add to Claude" button; the address is for the rest.
                Section {
                    Link(destination: Self.assistantsPage) {
                        labeled("Ask an AI assistant", "Connect Claude or another assistant to this week's deals")
                    }
                    .foregroundStyle(Palette.ink)
                    .accessibilityHint("Opens a page in your browser")
                    Button {
                        UIPasteboard.general.string = assistantsAddress
                        copiedAddress = true
                        Analytics.track("Copied Connector Address", ["stores_picked": store.favoriteStores.count])
                    } label: {
                        Label(copiedAddress ? "Copied" : "Copy the connector address", systemImage: copiedAddress ? "checkmark" : "doc.on.doc")
                    }
                } header: { Text("AI assistants") } footer: {
                    Text(store.favoriteStores.isEmpty
                         ? "It reads the same public deals as the website. Nothing from this app, like your list, is shared with it."
                         : "It reads the same public deals as the website. The address you copy names your stores, so answers rank those first. Your list stays on this device.")
                }
                .tint(Palette.accent)

                Section {
                    Button("Show the tour again", systemImage: "sparkles.rectangle.stack") { replayingTour = true }
                }

                // Help, privacy and where prices come from. The App Store listing's support and
                // privacy links go to the same two pages, and the footer is the site's own wording.
                Section {
                    Link(destination: Self.supportPage) {
                        labeled("Help and support", "Answers to common questions, and how to reach us")
                    }
                    .foregroundStyle(Palette.ink)
                    .accessibilityHint("Opens a page in your browser")
                    Link(destination: Self.privacyPage) {
                        labeled("Privacy", "What the app collects, and how to turn it off")
                    }
                    .foregroundStyle(Palette.ink)
                    .accessibilityHint("Opens a page in your browser")
                } header: { Text("About") } footer: {
                    Text("Prices come from each store's own flyer and can change, so check in store. Grocery Deals isn't affiliated with any store, and store names belong to their owners.")
                }

                // Which build this is: internal and public TestFlight builds share one app, so the
                // icon alone (DEV on internal ones) is easy to miss.
                Section {} footer: { BuildLabel() }

                DevMenuSection { DealsDevMenu() }
                }
                .listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden)
            .sheet(isPresented: $choosingList) { RemindersPicker(prompt: "settings") }
            .task {
                // `-scroll devices`, `alerts` or `list` (Debug only): show the sync line, the alert
                // settings or where the list lives, for simulator checks and store screenshots.
                guard let target = DebugArgs.value("-scroll"), ["devices", "alerts", "list"].contains(target) else { return }
                try? await Task.sleep(for: .seconds(1))
                proxy.scrollTo(target, anchor: target == "list" ? .center : .top)
            }
            }
            .background(Palette.ground)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } } }
            .fullScreenCover(isPresented: $replayingTour) { Welcome.view(.tourOnly) { replayingTour = false }.environment(store).environment(alerts) }
            .sheet(isPresented: $tipping) { TipSheet() }
            .sheet(item: $contacting) { ContactView(kind: $0, from: "settings").environment(store) }
        }
    }

    private func labeled(_ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.app(.headline))
            Text(sub).font(.app(.subheadline)).foregroundStyle(Palette.muted)
        }
    }
}

// MARK: Where the list lives

extension View {
    /// On the first add, asks where the list should live. Attached at the root and inside the
    /// deal sheet; whichever is on top asks (a sheet can't open from under another sheet).
    func asksWhereListLives(inDealSheet: Bool) -> some View { modifier(ListHomeAsker(inDealSheet: inDealSheet)) }
}

private struct ListHomeAsker: ViewModifier {
    let inDealSheet: Bool
    @Environment(ListStore.self) private var list
    @State private var asking = false

    func body(content: Content) -> some View {
        content
            .onChange(of: list.pendingAdd != nil) { _, pending in
                let onTop = inDealSheet == (DealsRouter.shared.openDealSheets > 0)
                if pending && onTop { asking = true }
            }
            .sheet(isPresented: $asking, onDismiss: {
                // Swiped away without choosing: keep it simple and keep the list here.
                if list.pendingAdd != nil { list.useApp(prompt: "first_add_dismissed"); list.finishPendingAdd() }
            }) {
                ListHomePrimer()
            }
    }
}

/// "Where should your list live?" Two equal choices, then (for Reminders) the list picker in
/// the same sheet, instead of a second sheet stacked on the first.
struct ListHomePrimer: View {
    @Environment(ListStore.self) private var list
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false
    @State private var loading = false

    var body: some View {
        if picking {
            RemindersPicker(prompt: "first_add")
        } else {
            ScrollView {
                VStack(spacing: Space.l) {
                    Buddy(.crow, mood: .happy, size: 64).hiddenWhenTextIsLarge()
                    Text("Where should your list live?")
                        .font(.app(.title2, .bold)).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    if let item = list.pendingAdd {
                        Text("Adding \u{201C}\(item.text)\u{201D}. Pick once; change it anytime from the List tab.")
                            .font(.app(.subheadline)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                    }
                    VStack(spacing: Space.s) {
                        option("A Reminders list", detail: "Share it with your household, add with Siri. The price and sale end go in the notes.",
                               systemImage: "checklist", busy: loading) {
                            loading = true
                            Task {
                                if await list.loadRemindersLists() {
                                    withAnimation(.snappy) { picking = true }
                                } else {
                                    list.useApp(prompt: "first_add")
                                    list.finishPendingAdd()
                                    dismiss()
                                }
                                loading = false
                            }
                        }
                        option("Here in Grocery Deals", detail: "Simple and private. Nothing leaves your iPhone.", systemImage: "iphone", busy: false) {
                            list.useApp(prompt: "first_add")
                            list.finishPendingAdd()
                            dismiss()
                        }
                    }
                }
                .padding(Space.xl)
            }
            .background(Palette.ground)
            .presentationDetents([.medium, .large])
            .presentationBackground(Palette.ground)
        }
    }

    private func option(_ title: String, detail: String, systemImage: String, busy: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Space.m) {
                Image(systemName: systemImage).font(.app(.title3)).foregroundStyle(Palette.accent).frame(width: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.app(.headline)).foregroundStyle(Palette.ink)
                    Text(detail).font(.app(.subheadline)).foregroundStyle(Palette.muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                if busy { ProgressView() } else {
                    Image(systemName: "chevron.right").font(.app(.subheadline, .semibold)).foregroundStyle(Palette.muted)
                        .accessibilityHidden(true)
                }
            }
            .padding(Space.l)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.large))
            .overlay(RoundedRectangle(cornerRadius: Radius.large).strokeBorder(Palette.line.opacity(0.7)))
            .contentShape(RoundedRectangle(cornerRadius: Radius.large))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// Pick your stores: a checklist, the same choice as onboarding's "Where do you shop?". Your
/// stores first, then the rest, each with where it is and how its week looks, so adding one
/// is an easy call. In Settings, and as a sheet from This week (YourStoresSheet).
struct YourStoresPicker: View {
    @Environment(FeedStore.self) private var store
    /// Where the change came from, for "Changed Your Stores": settings or sheet.
    var source = "settings"

    var body: some View {
        let stores = (store.feed?.stores ?? []).sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        let mine = stores.filter { store.isFavorite($0.id) }
        List {
            if !mine.isEmpty {
                Section("Your stores") { ForEach(mine) { row($0) } }
            }
            Section(mine.isEmpty ? "Pick the stores you shop at" : "Add a store") {
                ForEach(stores.filter { !store.isFavorite($0.id) }) { row($0) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ground)
        .navigationTitle("Your stores")
        .sensoryFeedback(.selection, trigger: store.favoriteStores)
    }

    private func row(_ s: Store) -> some View {
        let on = store.isFavorite(s.id)
        return Button { store.toggleFavorite(s.id, source: source) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.name).font(.app(.headline)).foregroundStyle(Palette.ink)
                    Text([s.towns, weekLine(s)].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.app(.subheadline)).foregroundStyle(Palette.muted)
                }
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "plus.circle")
                    .font(.app(.title3)).foregroundStyle(on ? Palette.accent : Palette.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? "Removes it from your stores" : "Adds it to your stores")
        .listRowBackground(Palette.surface)
    }

    /// "7 standouts this week", or why there's nothing.
    private func weekLine(_ s: Store) -> String {
        guard let r = store.rank(s.id), r.deals > 0 else {
            return s.status == "stale" ? (s.read_by_hand == true ? "New flyer not read yet" : "New flyer not up yet") : s.readThisWeek ? "No deals this week" : "Flyer not read this week"
        }
        return r.standouts > 0 ? "\(r.standouts) standout\(r.standouts == 1 ? "" : "s") this week" : "\(r.deals) deals this week"
    }
}

/// Trip plans, kept until the list, the deals or Your stores change (the List asks several
/// times a draw, like `DealMatches`).
final class TripPlans {
    private var version = ""
    private var known: TripPlan?

    func plan(version: String, make: () -> TripPlan) -> TripPlan {
        if version == self.version, let known { return known }
        let made = make()
        self.version = version
        known = made
        return made
    }
}

/// Plan my trip, on the List tab: the one store with the most of the list on sale, how your other
/// stores compare, and a way to see the list at one store's prices. It can be minimized to a
/// line, and Your stores can be changed from it.
private struct TripCard: View {
    let plan: TripPlan
    @Binding var collapsed: Bool
    /// The store whose prices the list is showing, if someone chose one.
    let shoppingAt: String?
    let shop: (String?) -> Void
    let changeStores: () -> Void
    let openStore: (String) -> Void

    private var total: Int { plan.asks.count }
    /// The store the card leads with: the one being shopped, or the best.
    private var lead: TripPlan.StorePlan? { shown.first { $0.store.id == shoppingAt } ?? plan.best }
    /// Your stores, or the best few of every store when none are picked, plus the one store
    /// elsewhere that beats them.
    private var shown: [TripPlan.StorePlan] { Array(plan.stores.prefix(plan.pickedStores ? 6 : 3)) + [plan.elsewhere].compactMap { $0 } }

    private var headline: String {
        guard let lead else { return plan.pickedStores ? "Nothing on your list is on sale at your stores" : "Nothing on your list is on sale this week" }
        return shoppingAt == lead.store.id ? "Shopping at \(lead.store.name)" : "\(lead.store.name) has the most of your list"
    }
    private var summary: String {
        guard let lead else { return "Stores usually still sell it all at regular price." }
        return "\(lead.covers) of your \(total) \(total == 1 ? "item is" : "items are") in its flyer this week."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Button {
                withAnimation(.snappy) { collapsed.toggle() }
                Analytics.track("Toggled Trip Card", ["collapsed": collapsed])
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Image(systemName: "cart").foregroundStyle(Palette.accent).hiddenWhenTextIsLarge()
                    VStack(alignment: .leading, spacing: 2) {
                        if collapsed {
                            Text(lead.map { "\($0.store.name): \($0.covers) of \(total) on sale" } ?? "Plan my trip")
                                .font(.app(.headline)).foregroundStyle(Palette.ink)
                        } else {
                            Text(headline).font(.app(.title3, .bold)).foregroundStyle(Palette.ink)
                            Text(summary).font(.app(.callout)).foregroundStyle(Palette.body)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: collapsed ? "chevron.down" : "chevron.up")
                        .font(.app(.subheadline, .semibold)).foregroundStyle(Palette.muted)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(collapsed ? "Minimized" : "Showing")
            .accessibilityHint(collapsed ? "Shows the trip plan" : "Minimizes the trip plan")

            if !collapsed {
                VStack(spacing: 0) {
                    ForEach(shown) { s in row(s) }
                }
                AdaptiveStack(spacing: Space.s) {
                    if let lead, shoppingAt != lead.store.id {
                        Button { shop(lead.store.id) } label: {
                            Text("Shop at \(lead.store.name)").font(.app(.headline)).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.glassProminent)
                        .accessibilityHint("Shows this store's prices on your list")
                    } else if shoppingAt != nil {
                        Button { shop(nil) } label: {
                            Text("Show the best price anywhere").font(.app(.headline)).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.glass)
                    }
                    Button(action: changeStores) {
                        Text(plan.pickedStores ? "Change stores" : "Pick your stores").font(.app(.headline)).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.glass)
                }
                .tint(Palette.accent)
            }
        }
        .padding(.vertical, Space.xs)
    }

    /// One store: its name, how much of the list is in its flyer as a bar and in words, and a
    /// way to its page. Tapping the row shops there.
    private func row(_ s: TripPlan.StorePlan) -> some View {
        let here = s.store.id == shoppingAt
        let mine = plan.elsewhere?.store.id != s.store.id
        return HStack(spacing: Space.s) {
            Button { shop(here ? nil : s.store.id) } label: {
                HStack(spacing: Space.m) {
                    Image(systemName: here ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(here ? Palette.accent : Palette.muted)
                    VStack(alignment: .leading, spacing: 4) {
                        // Side by side, or the count under the name at the largest text sizes,
                        // where side by side broke store names mid-word.
                        AdaptiveStack(spacing: 2) {
                            Text(s.store.name).font(.app(.callout, here ? .bold : .semibold)).foregroundStyle(Palette.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(s.covers) of \(total)").font(.app(.callout, .semibold)).foregroundStyle(Palette.ink).monospacedDigit()
                                .fixedSize()
                        }
                        ProgressView(value: Double(s.covers), total: Double(max(total, 1))).tint(Palette.accent)
                        if !mine { Text("Not one of your stores").font(.app(.footnote)).foregroundStyle(Palette.muted) }
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(s.store.name), \(s.covers) of \(total) on sale\(mine ? "" : ", not one of your stores")")
            .accessibilityAddTraits(here ? .isSelected : [])
            .accessibilityHint(here ? "Goes back to the best price anywhere" : "Shows this store's prices on your list")
            Button { openStore(s.store.id) } label: {
                Image(systemName: "chevron.right").font(.app(.subheadline, .semibold)).foregroundStyle(Palette.muted)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(s.store.name)")
        }
        .padding(.vertical, Space.xs)
    }
}

/// Your stores as a sheet from This week, so changing them is one tap away.
struct YourStoresSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            YourStoresPicker(source: "sheet")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
        .presentationDetents([.large])
    }
}

/// "Recipes with your list", under the list: recipes that use two or more of the things on it
/// that are on sale this week. The only part of the app that asks a server other than
/// seattlegrocery.deals, so it waits for a tap and says what it sends: the recipe search's ids
/// for those ingredients (from recipes.json), never what was typed. A changed list goes back to
/// the button.
struct ListRecipes: View {
    let ids: [String]
    @Environment(FeedStore.self) private var store
    @State private var state: Phase = .idle

    private enum Phase: Equatable {
        case idle, loading, none, failed
        case loaded(RecipeShelf, for: [String])
    }

    var body: some View {
        Group {
            switch state {
            case .loaded(let shelf, _):
                RecipeIdeas(shelf: shelf, bleed: Space.l)
            case .none:
                note("None of these recipes use two of them yet.", button: nil)
            case .failed:
                note("Couldn't reach recipe search.", button: "Try again")
            case .idle, .loading:
                ask
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.l)
        .onChange(of: ids) { _, now in
            if case .loaded(_, let asked) = state, asked == now { return }
            state = .idle
        }
        .onChange(of: store.vegetarianOnly) { state = .idle }
        // Simulator screenshots: -listRecipes find taps Find recipes.
        .task { if DebugArgs.value("-listRecipes") == "find", state == .idle { find() } }
    }

    private var ask: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeading(title: "Recipes with your list")
            Text("Ideas that use two or more things on your list that are on sale. Sends just those \(ids.count) ingredients to recipe search, nothing you typed.")
                .font(.app(.subheadline)).foregroundStyle(Palette.body)
                .frame(maxWidth: Wide.reading, alignment: .leading)
            Button(action: find) {
                Label(state == .loading ? "Finding recipes…" : "Find recipes", systemImage: "fork.knife")
                    .font(.app(.headline)).frame(minHeight: 44).padding(.horizontal, Space.s)
            }
            .buttonStyle(.glass)
            .disabled(state == .loading)
        }
    }

    private func note(_ text: String, button: String?) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeading(title: "Recipes with your list")
            Text(text).font(.app(.subheadline)).foregroundStyle(Palette.body)
            if let button {
                Button(button, action: find).font(.app(.headline)).buttonStyle(.glass).frame(minHeight: 44)
            }
        }
    }

    private func find() {
        let asked = ids
        let veg = store.vegetarianOnly
        state = .loading
        Task {
            do {
                let answer = try await RecipeSearch.recipes(with: asked, vegetarian: veg)
                let ideas = answer.recipes.filter { !veg || $0.veg }
                Analytics.track("Opened List Recipes", ["ingredient_count": asked.count, "result_count": ideas.count])
                guard ideas.count > 0 else { state = .none; return }
                let shelf = RecipeShelf(title: "Recipes with your list", note: "uses 2 or more", ideas: ideas, total: answer.total,
                                        more: RecipeSearch.searchLink(with: asked), from: "list")
                withAnimation(.snappy(duration: 0.25)) { state = .loaded(shelf, for: asked) }
                Announce.say("\(ideas.count) recipe ideas")
            } catch {
                Analytics.track("Opened List Recipes", ["ingredient_count": asked.count, "failed": true])
                state = .failed
            }
        }
    }
}

/// List items matched to this week's deals, kept until the deals change. matchDeal makes a pattern
/// for each word and checks every deal, and the List asks about each item several times a draw
/// (its group, its row, the count, the sort), so checking one thing off redid it all.
final class DealMatches {
    private var version = ""
    private var found: [String: Deal?] = [:]

    func deal(_ text: String, version: String, in deals: () -> [Deal]) -> Deal? {
        if version != self.version {
            found = [:]
            self.version = version
        }
        if let hit = found[text] { return hit }
        let deal = matchDeal(text, in: deals())
        found[text] = deal
        return deal
    }
}

/// "Internal TestFlight · 0.1.0 (13)" at the bottom of Settings.
private struct BuildLabel: View {
    var body: some View {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        let kind = switch BuildInfo.shared.kind {
        case .internalTestFlight: "Internal TestFlight"
        case .testFlight: "Public TestFlight"
        case .debug, .development: "Development build"
        case .appStore, nil: "Grocery Deals"
        }
        Text("\(kind) · \(version)")
            .font(.app(.footnote)).foregroundStyle(Palette.muted)
            .frame(maxWidth: .infinity, alignment: .center)
            .onAppear { BuildInfo.shared.resolve() }
    }
}

/// "iphone" or "ipad", for "kept in this app" lines.
@MainActor var deviceSymbol: String { UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone" }
