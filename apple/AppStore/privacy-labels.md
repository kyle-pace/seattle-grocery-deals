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
| Contact Info > Email Address | "Get in touch" form, only when the person types one | App Functionality (replying) | No | No |
| User Content > Customer Support | "Get in touch" form: what they write | App Functionality | No | No |
| Diagnostics > Other Diagnostic Data | "Get in touch" form: app version, device model, iOS version | App Functionality | No | No |

Not collected, and why:

- **Name, email, contacts, location, IDFA, IDFV, IP address:** never sent (Amplitude has IP, carrier,
  IDFV, city and DMA off in `Analytics.swift`). An email address only arrives through the
  "Get in touch" form (2026-12-13), when someone types one, and is declared above. Emails sent from
  Mail (the tip sheet's link) aren't counted as collection by the app.
- **The list, Your stores, settings:** stay on the device and in the person's own iCloud (CloudKit
  private database, key-value store). Apple doesn't count data the developer can't read.
- **"Find recipes" under the list:** sends ingredient names that matched deals to the recipe search,
  which answers and keeps nothing. Data used only to answer a request in real time isn't "collected"
  in Apple's sense.
- **"Think this is wrong?":** sends a store id only, with no ID or IP kept.
- **Push topics:** the device signs up to a topic per picked store in Firebase. Judgment call for Kyle:
  it's covered by Device ID (App Functionality) above, since the topics hang off the push token and
  aren't tied to a person. If Apple pushes back, add Other Data, App Functionality, not linked.

The three "Get in touch" types are not linked (Kyle, 2026-12-13, matching Recipe Aha): the app has no accounts, so a message is never tied to a user ID or anything else the app knows about the person. It only goes to the help desk to be answered. No data is used for tracking, so the app needs no App Tracking Transparency prompt.
