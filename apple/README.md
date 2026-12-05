# Grocery Deals for Apple devices (SwiftUI)

The iPhone and iPad app (SwiftUI). It replaced an earlier Expo app (decided 2026-10-24: Apple devices first, so widgets, Siri, the Watch and Liquid Glass are native).

## Build channels

Two channels, both TestFlight (owner's call, 2026-11-13; the rule for all his apps is in the principles block of `AGENTS.md`), and since 2026-11-14 two apps, so both sit on a phone at once:

1. **Deals Dev on internal TestFlight** (`apple/testflight.sh`, tags beginning with `dev-`): the main channel. Every build worth trying on a device goes here. It's its own app: the `DealsDev` target (widget `DealsDevWidget`, scheme "Deals Dev"), bundle ID `deals.seattlegrocery.dev`, the name "Deals Dev", the DEV icon, and Settings, Developer always on (`KitchenInternalBuild` in `Dev/Info.plist`). It joins the `new-deals-test` push topic, so test pushes and flyer alerts reach it. Own App Store Connect record and Xcode Cloud product.
2. **Deals on public TestFlight** (`apple/testflight.sh --external`, tags beginning with `beta-`): the `GroceryDeals` target, bundle ID `deals.seattlegrocery`, from a commit that has already run as Deals Dev. Later the App Store build comes from here too.

Both targets come from one template in `project.yml` (`DealsApp`, `DealsWidgetBase`), so they always have the same code; only the bundle ID, name, icon and Info.plist differ.

Before tagging, build and run on the Mac's iPhone and iPad simulators, so Xcode Cloud's hours aren't spent on compile errors. Installing Deals Dev straight onto a device (next section) is no longer routine: use it only when TestFlight can't do the job, like debugging on the device or an iOS beta the cloud can't build for. It installs over the TestFlight Deals Dev (same bundle ID).

## Build and install on your iPhone (the exception)

On the Mac mini, never the laptop (the script refuses to run there), with the iPhone paired to the mini over Wi-Fi: `phone deals` (or `phone` for both apps; see KitchenUI's `tools/phone`). In this repo:

```bash
apple/install-on-iphone.sh            # build what's checked out, install, open it
apple/install-on-iphone.sh --no-open
```

It builds the "Deals Dev" scheme: bundle ID `deals.seattlegrocery.dev` (widget `.dev.widget`), the name "Deals Dev" and a DEV icon (`AppIconDev`), the same app internal TestFlight delivers, so it replaces that one on the device. The build settings `BUNDLE_ID_SUFFIX`, `APP_NAME_SUFFIX` and `APP_ICON_SUFFIX` in `project.yml` are set only on the `DealsDev` targets.

The phone can be plugged in or paired over Wi-Fi (Xcode, Devices and Simulators, "Connect via network"), unlocked and trusted. Needs the KitchenUI package checked out at `~/Developer/KitchenUI` (next to this repo), Xcode (the beta while the phone runs an iOS beta) and XcodeGen (`brew install xcodegen`). The Xcode project is generated from `GroceryDeals/project.yml`; edit that, not the `.xcodeproj`. Signed with the paid developer account, so a phone build keeps opening for a year.

## TestFlight (Xcode Cloud)

TestFlight builds come from Xcode Cloud, not this Mac. Commit and push, then:

```bash
apple/testflight.sh            # tag the pushed commit dev-<version> and push the tag (Deals Dev)
apple/testflight.sh --dry-run  # show the version and tag only
```

The Deals Dev product's **TestFlight** workflow starts on any tag beginning with `dev-`, so weekly data merges and everyday pushes to `main` never make a TestFlight build. It archives the "Deals Dev" scheme (Release) on the latest release Xcode and uploads to the Deals Dev app in App Store Connect for internal testers. The version is `MARKETING_VERSION` in `project.yml`, the same for both apps; a second build of the same version is tagged `dev-<version>-2` and so on. **Xcode Cloud sets the build number** (its own counter, one per app), so don't upload from this Mac any more: a local upload would collide with those numbers. Tags beginning with `v` were the old internal builds of Deals itself (up to 2026-11-14).

### External testers

The Deals product's Xcode Cloud workflow, **TestFlight External**, builds tags that start with `beta-` (the `GroceryDeals` scheme) and sends them to the **External Testers** group. Apple reviews the first external build of each version (usually within a day); later builds of the same version mostly go straight out.

```bash
apple/testflight.sh --external            # tag beta-<version> and push
apple/testflight.sh --external --dry-run  # show the tag and the notes for testers
```

- Notes for testers ("What to Test") come from `GroceryDeals/TestFlight/WhatToTest.en-US.txt`, next to `ci_scripts`. Update it before each external build.
- The two workflows are on two Xcode Cloud products (Deals Dev and Deals). They differ in the scheme ("Deals Dev" or `GroceryDeals`), the start condition (tags beginning with `dev-` or with `beta-`), the archive's distribution (**TestFlight (Internal Testing Only)** or **TestFlight and App Store**), and the post-action (**TestFlight Internal Testing** or **TestFlight External Testing** with the External Testers group). Both need two secrets (see `ci_post_clone.sh`): `KITCHEN_GITHUB_TOKEN`, and `AMPLITUDE_API_KEY` (the Grocery Deals Amplitude key, from the key store). A build without the Amplitude key stops in `ci_post_clone.sh` instead of shipping with analytics off.
- External testing also needs App Store Connect's Test Information (beta description, feedback email, privacy policy link) and a contact for Apple's reviewer.
- Each external build is a second Xcode Cloud run, on the same 25 free hours a month.

How it fits together:
- `GroceryDeals/ci_scripts/ci_post_clone.sh` clones KitchenUI's `main` next to the repo, where `project.yml` expects the local package (`../../../KitchenUI`). Push KitchenUI changes before tagging.
- The `GroceryDeals` and "Deals Dev" schemes are shared (committed under `xcshareddata`) because Xcode Cloud only sees shared schemes; it's defined in `project.yml`.
- Packages resolve from the committed `Package.resolved` (Xcode Cloud turns automatic resolution off), so commit it after changing package versions.
- Free plan: 25 compute hours a month across all the account's apps.

Xcode Cloud can't register bundle IDs. Every app and extension bundle ID has to exist at https://developer.apple.com/account/resources/identifiers/list before its first cloud build, or the export fails with "Automatic signing cannot register bundle identifier" (Deals Dev's widget, `deals.seattlegrocery.dev.widget`, was registered by hand on 2026-11-14 for that reason). A new extension target means registering its ID there first. The same goes for capabilities: the iCloud containers (`iCloud.deals.seattlegrocery`, `iCloud.deals.seattlegrocery.dev`) and iCloud on each App ID are created by a signed build from the Mac with `-allowProvisioningUpdates`, or by hand at https://developer.apple.com/account/resources/identifiers/list/cloudContainer. CloudKit's schema is made in Development by the first save; deploy it to Production at https://icloud.developer.apple.com/dashboard/ before a public build.

App Store Connect: app "Seattle Grocery Deals", SKU `seattle-grocery-deals`. First build: 0.1.0 (1), 2026-10-26, uploaded from the Mac. Deals Dev is a second app record for `deals.seattlegrocery.dev`, never released; it only exists for internal TestFlight.

## Code

- `Sources/Models.swift`: the app feed (`/api/week.json`) types.
- `Sources/CloudSettings.swift`: mirrors Your stores, the filters, hidden seasons and price watches to the iCloud key-value store, so they follow the person between devices.
- `Sources/ListSync.swift`: syncs the in-app list through the person's private CloudKit database with `CKSyncEngine` (zone `List`, record type `ListItem`). State lives in Application Support/`list-sync.plist`. Launch with `-noSync` to turn both off.
- `Sources/FeedStore.swift`: loads the live feed. This week's saved copy shows at once and is replaced when the fetch lands; with nothing recent saved (a first launch, or a week away) the app shows a loading screen until live deals arrive, and only falls back to an older saved week or `Resources/week.json` when the site can't be reached. Fetches again when the app comes back after ten minutes. Builds its lists and lookups once per change (`Derived`): add new lists there, don't filter `items` in a view. Xcode Cloud refreshes `Resources/week.json` from the site on every TestFlight build (`ci_post_clone.sh`).
- `Sources/Theme.swift`: brings in KitchenUI, the design language shared with the Pantry app (`~/Developer/KitchenUI`, a local Swift package that must sit next to this repo): Atkinson Hyperlegible Next scaling with Dynamic Type, `Palette` colors for light and dark, and shared components. Deals adds only the yellow sale tag and the tier badges. Accessibility rules: never color alone, 44-point targets, every screen readable at the largest text sizes, VoiceOver labels and actions on every control.
- `Sources/DealViews.swift`: price tag, deal row, deal sheet.
- `Sources/Screens.swift`: This week, Stores, store page (weekly ad card, search in the store), pinned bars.
- `Sources/Aisles.swift`: the Aisles tab and one page per aisle (store chips, sort, search).
- `Sources/Search.swift`: the Search tab (the field at the bottom on iPhone, in place of the tab bar; picking the tab opens the keyboard), Spotlight indexing of the week's deals, and the router Siri and Spotlight use.
- `Sources/Flyer.swift`: the full-screen weekly ad viewer (page images, PDFs) and Safari's viewer for page-only stores.
- `Sources/Intents.swift`, `Entities.swift`, `SiriTools.swift`, `Skills.skillsbundle`: Siri and Shortcuts. Deals and stores as entities, the questions (this week at my stores, a store's deals, is it on sale, what on my list is on sale, plan my trip), the Siri AI tool conformances for iOS 27.3 and the skill that tells Siri how to use them.
- `Sources/Trip.swift`: plan my trip (the server's `plan_trip` in Swift), and `Sharing.publish`, which writes what the widgets need.
- `Shared/`: compiled into the app and the widget extension. `SharedState` (Your stores, the filters and the open list items, in the App Group), `DealsLink` (the `grocerydeals://` links) and the Add to List control's intent.
- `Widget/DealsWidget.swift`: Best This Week (follows Your stores; Home and Lock Screen sizes), Grocery List, and the Add to List control.
- `Sources/ListStore.swift`: the grocery list, in the app or in a Reminders list (EventKit); deal items carry price, store and the sale end date as the due date; whole-word matching of list items to deals.
- `Sources/ListScreens.swift`: List tab, Reminders list picker, Settings (privacy switch).
- `Sources/Analytics.swift`: Amplitude (Swift SDK), same project, events and privacy rules as the website: no IP, carrier, vendor ID or city. Off until the person says yes in onboarding (Amplitude isn't created before that); the switch in Settings changes the answer.
- `Sources/Push.swift`: Firebase Cloud Messaging, push only (no Firebase Analytics). Configures Firebase from `Resources/GoogleService-Info-Dev.plist` (and `-Prod` once that project exists), hands the APNs token over, and subscribes to `new-deals` when "New deals are in" is on (plus `new-deals-test` on the dev project). Tapping a push opens This week. Without a config file the app keeps the local Friday reminder.
- `Sources/Welcome.swift`: first-run onboarding, built on KitchenUI's `Onboarding`: welcome, your stores, alerts, how it works, then the usage question. Everything but the question can be skipped (Skip on a middle step skips that step only). Installs that ran 0.1.0 (sharing by default) skip onboarding and stay opted in; anyone who had turned the old switch off stays off. Settings has "Show the tour again". Simulator: `-onboarding question` jumps to the question on a fresh install.
- `Sources/DealsDevMenu.swift`: Settings, Developer (Debug, development-signed and internal TestFlight builds, never public TestFlight or the App Store; KitchenUI's `BuildKind`): onboarding and analytics tools from KitchenUI, plus reload or drop the saved week, ask where the list lives again, empty the in-app list, test notification, re-check or remove price watches, reset everything.
- `Sources/GroceryDealsApp.swift`: app entry, native tabs (Liquid Glass on iOS 26, sidebar on iPad), and Spotlight hand-off. The "where should your list live?" half sheet is in `ListScreens.swift`.

## Stages

1. **Done:** shell, live data, This week, Aisles, Stores, deal sheet, share.
2. **Done:** List (in the app or Reminders via EventKit), + and checkmark on every deal, Amplitude with private settings. (Trip plan dropped.)
2b. **Done:** alerts (`Sources/AlertsStore.swift`): new deals (a server push per store; a weekly local reminder without Firebase), ending soon, price watches.
3. **Done:** Siri and Shortcuts (`Sources/Intents.swift`: "Add to my grocery list in Deals", "What's on sale in Deals") and the Best This Week widget (`Widget/`).
3b. **Built, not yet on a device (2026-11-13):** Siri questions and Siri AI tools, widgets that follow Your stores, the Grocery List widget, the Add to List control, `grocerydeals://` links.
4. With the paid Apple account: **TestFlight done** (2026-10-26). **Firebase push wired up** (2026-10-26): dev project `seattle-grocery-deals-dev`, APNs key `62XWUGPJN9`, sent from the deploy workflow. Then Universal Links. The bundle IDs are final (2026-10-26): each app's ID is its domain written backwards, nothing added.

## The Amplitude key

The app's key isn't in the code. `Analytics.swift` reads it from Info.plist, which gets it from the `AMPLITUDE_API_KEY` build setting in `Analytics.xcconfig`, which includes the gitignored `Secrets.xcconfig` next to it. On the Mac, `node ~/Developer/ops/scripts/sync-keys.mjs` writes that file from the key store (`.agents/keys.json` says which key); in Xcode Cloud, `ci_post_clone.sh` writes it from the workflow's secret. With no key, analytics stays off. The website's key is public and stays in `config/site.json`.
