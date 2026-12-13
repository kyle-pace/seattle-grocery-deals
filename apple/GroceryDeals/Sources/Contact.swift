import SwiftUI
import KitchenUI

// "Get in touch": the website's /contact/ form, in the app (2026-12-13, modeled on Recipe Aha's
// ReportProblemView). It posts to the same place as the site, mcp.seattlegrocery.deals/contact,
// which files each message as a request in Kyle's Jira Service Management (the SGD space).
// Nothing about Jira is in the app: no keys, no addresses but the Worker's.
//
// What a message sends: what it's about, the words typed, an email only if one is given, the
// store or deal it was opened from, and the app's version, build, device model and iOS version.
// That is what App Store Connect's App Privacy answers declare (apple/AppStore/privacy-labels.md).

enum ContactKind: String, CaseIterable, Identifiable {
    case feedback, broken, price, store, owner, other
    var id: String { rawValue }
    /// The site's menu, in the person's own words (mcp/src/contact.js KINDS).
    var title: String {
        switch self {
        case .feedback: "Share feedback or an idea"
        case .broken: "Report a bug or something not working"
        case .price: "Report a wrong price or deal"
        case .store: "Suggest a store, market or shop"
        case .owner: "I run a store listed here"
        case .other: "Something else"
        }
    }
    var prompt: String {
        switch self {
        case .feedback: "What's working, what isn't, what would help"
        case .broken: "What happened, and what you expected"
        case .price: "What's wrong with it (optional)"
        case .store: "The store's name and neighborhood, and a link to its weekly ad if it has one"
        case .owner: "What you'd like changed"
        case .other: "Your message"
        }
    }
    /// Kinds that can't be sent without words (the Worker's NEEDS_NOTE).
    var needsNote: Bool { self != .price }
    /// Kinds where picking a store helps.
    var asksStore: Bool { self == .price || self == .owner || self == .broken }
}

struct ContactView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(FeedStore.self) private var feed
    @State private var kind: ContactKind
    @State private var storeID: String
    @State private var note = ""
    @State private var email = ""
    @State private var keepDeal = true
    @State private var sending = false
    @State private var problem: String?
    @State private var sent = false
    @FocusState private var focus: Field?
    let deal: Deal?
    let from: String

    enum Field { case note, email }

    static let endpoint = URL(string: "https://mcp.seattlegrocery.deals/contact")!
    static let fallback = "Sending isn't working right now. Please email \(SendFeedback.address) instead."

    init(kind: ContactKind = .feedback, deal: Deal? = nil, from: String) {
        _kind = State(initialValue: kind)
        _storeID = State(initialValue: deal?.store ?? "")
        self.deal = deal
        self.from = from
    }

    var body: some View {
        NavigationStack {
            Group {
                if sent { done } else { form }
            }
            .background(Palette.ground)
            .navigationTitle("Get in touch")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }
                if !sent {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Send") { Task { await send() } }
                            .disabled(sending)
                    }
                }
            }
        }
        .onAppear {
            Analytics.track("Opened Contact Form", ["opened_from": from, "message_kind": kind.rawValue])
        }
    }

    private var form: some View {
        Form {
            Group {
                Section {
                    Picker("What's it about?", selection: $kind) {
                        ForEach(ContactKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    .font(.app(.headline))
                    if kind.asksStore, let stores = feed.feed?.stores, !stores.isEmpty {
                        Picker("Store", selection: $storeID) {
                            Text("None").tag("")
                            ForEach(stores.sorted { $0.name < $1.name }) { Text($0.name).tag($0.id) }
                        }
                        .pickerStyle(.navigationLink)
                        .font(.app(.headline))
                    }
                    if let deal, kind == .price {
                        Toggle(isOn: $keepDeal) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Include this deal").font(.app(.headline))
                                Text("\(deal.name), \(deal.text) at \(feed.storeName(deal.store))")
                                    .font(.app(.subheadline)).foregroundStyle(Palette.muted)
                            }
                        }
                        .tint(Palette.accent)
                    }
                }

                Section {
                    TextField(kind.prompt, text: $note, axis: .vertical)
                        .lineLimit(5...12)
                        .font(.app(.body))
                        .focused($focus, equals: .note)
                        .accessibilityLabel(kind.needsNote ? "Message" : "Message, optional")
                } header: { Text(kind.needsNote ? "Message" : "Message (optional)") }

                Section {
                    TextField("you@example.com", text: $email)
                        .font(.app(.body))
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .accessibilityLabel("Email, optional")
                } header: { Text("Email (optional)") } footer: {
                    Text("Only if you'd like a reply. It's used for that and nothing else.")
                }

                if let problem {
                    Section {
                        Label(problem, systemImage: "exclamationmark.triangle")
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.ink)
                    }
                }

                Section {} footer: {
                    Text("Your message goes to Grocery Deals' help desk with the app's version and your device model, so a bug can be found. See Privacy in Settings for more.")
                }
            }
            .listRowBackground(Palette.surface)
        }
        .scrollContentBackground(.hidden)
        .overlay { if sending { ProgressView("Sending").padding().background(Palette.surface, in: .rect(cornerRadius: 12)) } }
    }

    private var done: some View {
        VStack(spacing: Space.m) {
            Image(systemName: "checkmark.circle").font(.system(size: 44)).foregroundStyle(Palette.accent).accessibilityHidden(true)
            Text("Thanks, it's sent").font(.app(.title2, .bold)).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            Text(email.isEmpty ? "It's on its way. You didn't leave an email, so there won't be a reply." : "You'll hear back at \(email) if there's a question or an answer.")
                .font(.app(.body)).foregroundStyle(Palette.body).multilineTextAlignment(.center)
            Button("Done") { dismiss() }
                .font(.app(.headline)).frame(minHeight: 44)
        }
        .padding(Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func send() async {
        problem = nil
        let words = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if kind.needsNote && words.isEmpty {
            problem = "Write a few words in your message."
            focus = .note
            Announce.say(problem!)
            return
        }
        if kind == .price && words.isEmpty && !(deal != nil && keepDeal) {
            problem = "Say which deal looks wrong."
            focus = .note
            Announce.say(problem!)
            return
        }
        if !address.isEmpty && !(address.contains("@") && address.split(separator: "@").last?.contains(".") == true) {
            problem = "That email doesn't look right. Check it, or leave it empty."
            focus = .email
            Announce.say(problem!)
            return
        }

        var body: [String: Any] = ["kind": kind.rawValue, "note": words, "app": Self.appInfo]
        if !address.isEmpty { body["email"] = address }
        if kind.asksStore, !storeID.isEmpty { body["store"] = storeID }
        if let deal, kind == .price, keepDeal { body["deal"] = ["item": deal.name, "price": deal.text, "store": deal.store] }

        sending = true
        defer { sending = false }
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 200 {
                Analytics.track("Sent Contact Message", ["message_kind": kind.rawValue, "opened_from": from, "has_email": !address.isEmpty, "has_store": body["store"] != nil])
                sent = true
                Announce.say("Sent")
                return
            }
            let said = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            problem = said ?? Self.fallback
            Analytics.track("Failed Contact Message", ["message_kind": kind.rawValue, "reason": status == 429 ? "busy" : status == 400 ? "invalid" : "error"])
        } catch {
            let offline = (error as? URLError).map { [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains($0.code) } ?? false
            problem = offline ? "You're offline. Your message is still here: send it again once you're back online." : Self.fallback
            Analytics.track("Failed Contact Message", ["message_kind": kind.rawValue, "reason": offline ? "offline" : "network"])
        }
        Announce.say(problem ?? "")
    }

    /// Version, build, device model ("iPhone17,1") and iOS, so a bug report says where it happened.
    static var appInfo: [String: String] {
        let info = Bundle.main.infoDictionary
        var sys = utsname()
        uname(&sys)
        let model = withUnsafeBytes(of: &sys.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return [
            "version": info?["CFBundleShortVersionString"] as? String ?? "",
            "build": info?["CFBundleVersion"] as? String ?? "",
            "device": model,
            "os": "iOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
        ]
    }
}
