# App Store listing (draft)

Drafted 2026-12-06 for the first App Store release. Paste into App Store Connect, app
"Seattle Grocery Deals". Kyle approves the final words. Limits are Apple's; counts are checked.

## App Information

- **Name** (30): Seattle Grocery Deals. Stays as is: "Grocery Deals" alone is taken on the App Store.
- **Subtitle** (30): `Weekly sales at local markets` (29)
- **Category:** Food & Drink, secondary Shopping
- **Privacy Policy URL:** https://seattlegrocery.deals/privacy/
- **Age rating:** answer "None" to every question in the questionnaire. The app has no user content,
  no chat, no web browsing beyond opening a store's flyer or a recipe in Safari's viewer, no gambling,
  no ads. Expected result: 4+.
- **Content rights:** answer **Yes**, the app shows third-party content (prices and store names from
  flyers), and **Yes**, you have the rights to use it: prices are facts, store names only name the store
  (no logos), and flyers are linked, not copied.

## Version page

- **Support URL:** https://seattlegrocery.deals/support/
- **Marketing URL:** https://seattlegrocery.deals/app/
- **Keywords** (100): `asian market,seafood,produce,meat,fish,weekly ad,flyer,coupon,supermarket,food,bellevue,tacoma,kent` (99).
  Mostly food and grocery words (Kyle, 2026-12-13), plus three towns with many stores. "Seattle",
  "grocery" and "deals" are already in the name, and "weekly", "sales", "local" and "markets" are in the
  subtitle. Apple counts those words, so repeating them here wastes space. No store names: Apple rejects
  other companies' names in keywords (guideline 2.3.7).
- **Promotional text** (170):
  > This week's sales from Seattle's Asian markets, seafood shops and co-ops, read from each store's own flyer. Pick your stores and see which one is worth the trip.
- **Description:**

  > Some of the best grocery prices in Seattle are in flyers you'd never see. Seattle Grocery Deals reads the weekly flyers from the city's Asian markets, seafood shops, co-ops and specialty grocers, so you can see what's cheap where before you go.
  >
  > Pick your stores
  > Choose the stores you actually shop at. This week ranks them by how good their week is, and points out a store elsewhere when it's having a far better one.
  >
  > A list that knows what's on sale
  > Add a deal, or type what you need, and the list shows where it's on sale. Plan my trip tells you which of your stores covers the most of it. Keep the list in the app or in a Reminders list you already share.
  >
  > Alerts you choose
  > Hear when new deals are in for your stores, when a sale is about to end, or when something you watch goes on sale.
  >
  > Recipe ideas
  > Swipe up on a deal for recipes from independent cooks that use it.
  >
  > Widgets, Siri and iPad
  > Best This Week and your list on the Home and Lock Screens. Ask Siri what's on sale. Your list and stores stay the same on your iPhone and iPad through your own iCloud.
  >
  > Private by design
  > No accounts, no ads, nothing sold. Usage is only shared if you say yes, and you can change that anytime.
  >
  > Prices come from each store's flyer and can change, so check in store. Seattle Grocery Deals isn't affiliated with any store.

- **Copyright:** `2026 Kyle Pace`
- **Version:** stays 0.1.0 until Kyle says otherwise (AGENTS.md: the version changes only on his call).

## In-app purchases to attach to this version

`deals.seattlegrocery.tip.small`, `.tip.big`, `.tip.pastry` (Ready to Submit) and `.tip.one`
(still needs its review screenshot: launch a Debug build with `-sheet tips -TipJarDemo -onboarding skip`).

## App Review notes

> Seattle Grocery Deals shows this week's sale prices from about 16 Seattle-area specialty grocers. A routine reads each store's public weekly flyer and publishes the prices to https://seattlegrocery.deals, which the app downloads. No account or sign-in is needed.
>
> Things to try: pick a few stores on first launch, open This week, tap + on a deal to add it to the list, then open the List tab to see Plan my trip. The app also has widgets, a Control Center control, Siri and Shortcuts actions, iCloud sync of the list, and optional tips (consumable in-app purchases that unlock nothing).
>
> Prices and store names are factual information from public flyers; the app links to each store's own flyer page instead of copying it, and says it isn't affiliated with any store (Settings > About). Store owners can ask for corrections or removal at hello@seattlegrocery.deals.

Contact for the reviewer: Kyle's name and phone, entered in App Store Connect (not kept in the repo).

## Screenshots (after the new logo lands)

One set for iPhone 6.9" (1320 x 2868) and one for iPad 13" (2064 x 2752); Apple scales them down for
smaller devices. The UI walk-through (`apple/GroceryDeals/UITests/WalkThrough.swift`, branch
`ui-walkthrough`) can capture them on the simulators. Suggested five: This week with stores picked, a
deal with recipe ideas, the list with Plan my trip, the widgets on a Home Screen, a dark-mode iPad view.
