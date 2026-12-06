# App Privacy answers (draft)

Drafted 2026-12-06 for App Store Connect > App Privacy. Must match the privacy manifest
(`apple/GroceryDeals/Shared/PrivacyInfo.xcprivacy`) and the privacy page (`privacyPage` in
`scripts/build.mjs`). If one changes, change all three.

**Do you or your third-party partners collect data from this app?** Yes.

| Data type | Collected by | Used for | Linked to the person? | Tracking? |
|---|---|---|---|---|
| Usage Data > Product Interaction | Amplitude, only after the person says yes | Analytics | No | No |
| Purchases > Purchase History | Amplitude (Finished Tip), only after yes | Analytics | No | No |
| Identifiers > Device ID | Amplitude's random ID (after yes); Firebase's push token and installation ID | Analytics, App Functionality | No | No |

Not collected, and why:

- **Name, email, contacts, location, IDFA, IDFV, IP address:** never sent (Amplitude has IP, carrier,
  IDFV, city and DMA off in `Analytics.swift`). Feedback emails are sent by the person from Mail, which
  Apple doesn't count as collection by the app.
- **The list, Your stores, settings:** stay on the device and in the person's own iCloud (CloudKit
  private database, key-value store). Apple doesn't count data the developer can't read.
- **"Find recipes" under the list:** sends ingredient names that matched deals to the recipe search,
  which answers and keeps nothing. Data used only to answer a request in real time isn't "collected"
  in Apple's sense.
- **"Think this is wrong?":** sends a store id only, with no ID or IP kept.
- **Push topics:** the device signs up to a topic per picked store in Firebase. Judgment call for Kyle:
  it's covered by Device ID (App Functionality) above, since the topics hang off the push token and
  aren't tied to a person. If Apple pushes back, add Other Data, App Functionality, not linked.

No data is used for tracking, so the app needs no App Tracking Transparency prompt.
