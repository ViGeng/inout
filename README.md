# In-out

In-out tracks transactions and holdings on iPhone, iPad and Mac. [Version 1.1.0](https://github.com/ViGeng/inout/releases/tag/v1.1.0) brings transactions and schedules into one editor. Before opening an existing ledger, read [Database upgrades](#database-upgrades).

## Install or update on Mac

With the full version of Xcode installed, double-click [Install.command](Install.command) in Finder or run `./Install.command` in the project root. Xcode builds a Release version for this Mac using local ad hoc signing. The build includes uncommitted changes. The script does not pull from Git.

The script checks the top level of `~/Applications` and `/Applications` for the bundle identifier `com.vigeng.inout`. It updates a single existing copy in place or installs a new copy at `~/Applications/inout.app`. If it finds multiple copies or an unsafe destination, it stops without replacing anything.

The script verifies the build before asking running copies of inout to quit, including debug builds launched from Xcode. It then swaps in the new app and opens it. The installer leaves the database, preferences and photos in place.

To try the build in a separate folder without quitting or launching inout, run `./Install.command --install-only "$HOME/Desktop/Inout Test"`.

## Homebrew

You can install In-out from [ViGeng's Homebrew tap](https://github.com/ViGeng/homebrew-tap) with `brew install --cask vigeng/tap/inout`. The app supports Apple Silicon and Intel Macs running macOS 13.5 or later. It uses ad hoc signing and has no Apple notarization. The cask leaves macOS quarantine checks in place.

## Features

- Choose a category, enter an amount and select the currency on the same row. Notes are optional. Older records keep their titles.
- In-out opens on **Transactions**. **Activity** shows posted transactions, **Outstanding** shows reimbursable expenses with a balance and **Schedules** shows repeating plans.
- The **+** button lets you choose **Income** or **Expense**. **Repeat** defaults to **Never** in Activity and **Monthly** in Schedules. Income and expenses can repeat until an optional end date. Reimbursable expenses and entries with photos stay one-time.
- On Mac and wide iPad windows, the right column shows the selected record or the new transaction form. You can browse other records and return to **Draft** until you save, cancel or close the window. On iPhone and narrow iPad windows, tapping a row opens its details and the same form appears in a sheet when you add a transaction.
- In Activity, **All sources** lets you filter by **From schedule**, **One-time** or **Unknown**. A repeat icon marks generated transactions. You can open a plan from an entry or choose a linked entry in the plan. Deleting the plan keeps those entries.
- On iPhones running iOS 26 or later, the magnifying glass beside the tabs searches the whole ledger. The results appear in groups. Each group shows up to three matches until you choose **Show all**. Your current transaction filters stay in place when you return to the tab.
- On Mac, iPad and earlier iPhones, search filters the current view. Transaction searches accept either `12,50` or `12.50` for the same amount.
- Delete a row with a swipe on iPhone or its context menu on Mac.
- Dashboard shows monthly income, expenses and balance. The chart spans six calendar months ending at the latest transaction in the selected summary currency.
- On Mac, Dashboard uses the same split layout as Transactions. Select a month in the sidebar to see its category breakdown below the chart. The latest matching month appears by default, and the chart uses the selected row’s currency.
- Monthly category breakdowns show spending shares using positive category totals. Credits remain in net expenses.
- Open **Dashboard → Exchange Rates** to set a manual exchange rate into your local currency. Each transaction uses the latest rate effective on its date. The app falls back to fixed estimates in `CurrencyConverter.swift`, then shows currencies with no rate separately. Rates are device-local preferences and are excluded from CSV and database snapshots.
- Monthly summaries display whole numbers. Outstanding balances keep their original precision.
- CSV import/export for transactions (photos ignored). Export uses ISO 8601 timestamps. Import supports UTF-8 BOM, quoted multi-line fields and date-only values (YYYY-MM-DD).
  - Use the column order `title,amount,currency,type,category,notes,timestamp`. The header is optional. Quote amounts with a decimal comma, e.g. `"12,34"`. Omit thousands separators.
  - Rows with invalid amounts, timestamps, types or column counts are skipped. The CSV type for an expense is `Outcome`. Blank types default to `Outcome`.
  - Refundable deposits and advances use the type `Reimbursable`. When any transaction has money returned, the export adds a final `repayments` column. Each entry pairs a date with an amount in the original currency, as in `2026-02-01=30|2026-02-10=70`. The importer accepts both formats and skips a whole row if its repayment history is invalid.
  - Import Settings controls duplicate detection across saved transactions and earlier rows. By default, amount, title, type and currency must match within one minute. Turn all checks off to retain repeated rows.

## Start a transaction from Shortcuts

On iPhone or iPad, open Shortcuts and add **New Expense** or **New Income** from In-out. Both actions open a one-time transaction in the existing editor. Leave all fields empty to start a blank form with the default currency. For example, a shortcut can pass `3.50` as the amount, `EUR` as the currency and `Coffee` as the category.

- The amount accepts a decimal point or comma. An invalid amount stays blank until you correct it.
- An omitted currency uses the local default. An unsupported currency requires you to choose one.
- A category matches a unique existing name for that transaction type. An unknown or ambiguous name stays unselected.
- The editor keeps the supplied note and lets you change it.

Check the draft and tap **Save** to record it. Canceling leaves the ledger unchanged. If a draft is already open, finish it first. Additional requests wait in memory and are lost if the app quits. The foreground window removes each request from the queue only when the matching editor appears.

The editor and the [App Intents adapter](inout/TransactionIntents.swift) use the same [transaction input](inout/TransactionInput.swift). A new input adapter can prepare the same fields using local options. Preparation never creates a category or writes a transaction. The app keeps the existing local save path. It does not expose the ledger over the network.

## Assets

Open **Assets** and add an account for a bank, brokerage or exchange. Select the account and choose **Add Holding**. Enter the holding's name, category and currency. Record its total value on the selected date. The app does not fetch prices.

Select a holding to update its value. Selecting a history entry lets you correct that day's value. Record zero when you close a position and want to keep its history. Deleting a holding removes its values from the portfolio.

The account and portfolio views carry each holding's last value forward and show a separate chart and category breakdown for each currency. Changes include deposits and withdrawals. Asset values stay separate from income, expenses and transaction CSV files.

## Refunds and reimbursements

For a rental deposit or a ticket that your employer will repay, choose **Expense** and turn on **Reimbursable**. The switch starts off in **Activity** and on in **Outstanding**. You can also open a saved expense and choose **Edit** to change the switch without creating another transaction. The original category stays in place. Once you record a refund or repayment, the app locks the switch, type and currency.

Choose **Record Repayment** on the expense as money comes back. **Outstanding** shows expenses that still have a balance. Dashboard shows the remaining totals by currency and excludes both the expense and its repayments from monthly income and spending. A search for **Expense** includes reimbursable expenses. A search for **Reimbursable** finds them even after settlement.

For a purchase you return, open the original expense and choose **Record Refund**. A partial refund leaves the net expense in the original month and category, using the exchange rate on the purchase date. A full refund brings the expense to zero. The transaction and its photos remain available.

Both actions are also available from the transaction’s context menu. The form fills in the remaining amount. You can enter a smaller amount and select the return date. The app closes the balance when it reaches zero. To correct a mistake, remove the individual entry from the transaction history. Deleting the original transaction removes it and its repayment history from the current view. Earlier versions remain in the local ledger.

You can search Transactions by the original amount, the remaining balance or the status shown on the row.

## Query monthly spending locally

The dashboard and the [monthly spending query](inout/MonthlySpending.swift) share the same transaction arithmetic. A native caller provides its managed object context and the ledger's local rate history. The caller also chooses the target currency and time zone.

```swift
let query = MonthlySpendingQuery(context: context, target: "EUR", history: history)
let report = try query.summary(containing: date, timeZone: timeZone)
```

The [Core Data adapter](inout/CoreDataMonthlySpending.swift) fetches purchases in the requested calendar month. The interval ends just before the next month starts. A later refund reduces the original purchase using its original rate. Reimbursable advances and income are excluded. Amounts without a conversion rate stay in the original currency.

The result contains the month start, time zone identifier and net expenses by currency. An empty month returns an empty dictionary. The query has no network endpoint and does not give a chat client access to the ledger. A future remote adapter will need an explicit permission decision before it can return a financial summary.

## Local ledger and migration

The app saves one immutable, versioned event for each database save. The event and the current records commit together. Edits and deletions leave earlier values in the local database, including notes. CSV imports record a batch in one event. The ledger records photo references and order. The image files remain separate, and deleting a photo can remove the file.

Each transaction and schedule has its own stable `ledgerID`. A generated transaction also stores the source kind and the source's ledger ID. The `TransactionSource` protocol lets a source link its entries and query them by ID. One save can record a new plan and three due transactions in one event. Only the three transactions affect Dashboard. Earlier entries without a source and CSV imports appear as **Unknown** because CSV does not carry these links.

The first launch after upgrading records the existing rows in one opening event. It cannot recover changes made before the upgrade. Exchange rates remain device preferences.

Views read current Core Data records. For maintenance, a developer can call `LedgerContext.rebuildProjections()` on an idle context before displaying views. It replays the ledger without creating new events and rolls back if restoration fails. A newer event format blocks writes until the app supports it.

## Demo Video

![Demo](assets/demo.gif)

## Roadmap

- [ ] **iCloud Sync:** Integrate iCloud synchronization for seamless data access across devices. (Unfortunately, I cannot afford the Apple Developer Program at the moment, so this feature is not implemented yet.)
- [x] **Recurring Transactions:** Generate due transactions on save, launch and return to the foreground. The end date is inclusive.
- [x] **Export/Import:** Implement features to export and import transaction data. The import/export file should be in csv format and ignore all photos (currently).
- [x] The app icon adapts to light, dark and tinted appearances on supported systems. Xcode builds it from [two vector layers](inout/Inout.icon) and supplies fallback icons for older systems.
- [ ] **AI Integration:** Import transactions from photos/files(pdf for example) using AI to recognize text and amounts.

## License

This work is licensed under a [Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International License](http://creativecommons.org/licenses/by-nc-sa/4.0/).

[![CC BY-NC-SA 4.0](https://licensebuttons.net/l/by-nc-sa/4.0/88x31.png)](http://creativecommons.org/licenses/by-nc-sa/4.0/)

**You are free to:**

- **Share** — copy and redistribute the material in any medium or format
- **Adapt** — remix, transform, and build upon the material

**Under the following terms:**

- **Attribution** — You must give appropriate credit, provide a link to the license, and indicate if changes were made
- **NonCommercial** — You may not use the material for commercial purposes
- **ShareAlike** — If you remix, transform, or build upon the material, you must distribute your contributions under the same license as the original

© 2025 ViGeng. All rights reserved under CC BY-NC-SA 4.0.

## Database upgrades

The Transactions update adds two optional fields for source links. Existing transactions keep their IDs. The upgrade leaves their sources unknown, even when a schedule has the same amount and date. To try the update without opening your current database, use [Samples.command](Samples.command).

The app can upgrade databases from earlier releases and from the separate Assets and ledger builds. After upgrading, use this build or a newer compatible version to open the database. Older builds cannot read the combined schema. Before migrating an incompatible SQLite store, it creates and checks a snapshot in `Migration Backups` beside the database. If the store cannot open, the app offers a retry and can export the snapshot when one was created. Snapshots contain private transaction data and photo references. The image files remain in the separate Photos folder. Keep both when making a manual backup.

## Try the sample data

On a Mac with Xcode installed, double-click [Samples.command](Samples.command). It builds a temporary copy with a separate app identifier and local ad hoc signing. It leaves your installed app in place.

You can also open [inout.xcodeproj](inout.xcodeproj) in Xcode, select the **inout Samples** scheme and run it on a Mac or iPhone simulator. Look for **1,000 transactions** and **Sample data resets on quit.** On Mac, the notice sits below the sidebar list. The regular scheme uses your real ledger.

Each launch starts a fresh in-memory ledger with 1,000 transactions across six currencies. This count includes transactions from recurring schedules. The sample scheme uses EUR for summaries. Sample exchange rates stay in memory, and photo attachments are disabled. Files you explicitly export remain on disk.

### Check the starting balances and schedules

The [scenario file](inout/Preview%20Content/Scenarios.csv) supplies specific cases alongside generated purchases and recurring entries. On iPhones running iOS 26 or later, tap the magnifying glass and enter `EUR`. You will see matching transactions and schedules, followed by monthly summaries and assets. The **Sample bank** result includes its matching holdings. On other devices, open **Transactions** and search by title in **Activity** or **Schedules**.

| What can I check? | What should I see? |
| --- | --- |
| How do I follow a schedule? | In Schedules, **Museum pass** shows one ended plan. Its three linked transactions total 45 EUR. Each opens the original plan. |
| How do I check the source filter? | In Activity, **One-time** includes **Lunch at the market**. **From schedule** includes the three **Museum pass** entries. **Unknown** includes the CSV purchases. |
| How do unusual months look? | The emergency roof repair puts September 2026 in deficit. The insurance payment arrives in October. |
| What is still outstanding? | Two repayments leave 125 EUR on **Studio deposit**. **Airport shuttle** still has 30 USD outstanding. |
| How do returns affect spending? | **Raincoat** costs 49 EUR in October after a November refund. **Headphones** costs zero after a full refund. |
| Which similar entries survive? | Two **Platform ticket** purchases are 61 seconds apart. **Shared table** has an income and an expense at the same time. |
| How does the app handle precision and missing rates? | **Cloud usage** costs 0.0075 USD. The 2,400 JPY purchase in May 2026 appears separately until you add a rate. |
| How do calendar boundaries work? | **Museum pass** bills on January 31, February 29 and March 31 of 2020. **Annual membership** moves from February 29 to February 28 in shorter years. |
| How do short schedules work? | **Shanghai meal allowance** covers seven consecutive days across two months. **Language tutoring** pays every two weeks across New Year. |
| Which schedules are still pending? | **Music subscription** has a next payment. **Final bike instalment** has one payment left. Other schedules have ended. |

In **Assets**, the sample bank's EUR balance rose from 1,000 to 1,500 and closed at 1,200 when the reserve reached zero. The USD balance stayed at 400.

### Try additional imports

Open **Transactions**, then choose **Import and Export**. Try each sample in a fresh session with the default duplicate settings. You can also use **Import CSV** with either linked file.

| Sample | What should happen on the first import? | What should happen on a repeat? |
| --- | --- | --- |
| [Household](inout/Preview%20Content/Household.csv) | The app imports 12 rows and six repayments. | The app detects 12 duplicates. |
| [Import checks](inout/Preview%20Content/ImportChecks.csv) | The app imports four rows, skips seven invalid rows and detects one duplicate. | The app skips seven invalid rows and detects five duplicates. |
| **10,000 transactions** | The app adds 24 months of varied transactions from 2022 and 2023. The count reaches 11,000. | The app detects 10,000 duplicates. |

With **Household**, the count rises to 1,012. The March 2024 dashboard shows 3,000 EUR in income and 950 EUR in expenses. The April refund reduces the March clothing total to 40 EUR. The 1,200 JPY book stays separate. The new deposit and taxi balances bring the outstanding totals to 300 EUR and 90 USD.

With **Import checks**, search for `東京` to find the 12.34 EUR purchase with a two-line note. Two bus fares survive because one occurred 61 seconds after the first. The fare at exactly 60 seconds counts as a duplicate.

For a performance check, compare the elapsed times in the first and second import alerts on the same device. The timer includes reading or generating the CSV and saving the batch. It excludes subsequent scrolling and search. These timings describe the in-memory session. SQLite storage can perform differently.

## Tests

GitHub Actions builds the shared `inout` scheme and runs `inoutTests` on macOS and an iPhone simulator for pull requests and pushes to main. You can also start the workflow manually. The tests cover ledger replay, migration from the preceding combined schema and the transaction filters. UI tests use isolated data to check linked records on iPhone, draft retention on iPad and the side-by-side editor on Mac.

Run the macOS suite locally with a full Xcode installation. If Xcode cannot find a development certificate, append `CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Manual` for local ad hoc signing.

```sh
xcodebuild test -project inout.xcodeproj -scheme inout -destination 'platform=macOS' -only-testing:inoutTests
```

## Publishing a Homebrew release

The Apple tests workflow also builds a universal app on macOS, packages it and checks installation and removal in a temporary tap on the runner. Pull requests, branch pushes and manual runs do not publish anything.

1. When a release is authorized, push a new tag in the form `vX.Y.Z` to `ViGeng/inout`. After the tests and cask checks pass, the workflow attaches the ZIP and its SHA-256 checksum to a draft GitHub release.
2. Download the draft assets and verify the checksum and both architectures’ signatures. Check the archive for private data and confirm the tag still points to the reviewed commit. Preserve the hidden commit marker when editing the notes. Publish the draft and verify that the public download matches the reviewed ZIP.
3. After publication, run `python3 .github/scripts/update-homebrew.py vX.Y.Z` from the same tagged checkout. For v1.1.0, use the corrected updater on `main` because the tagged version uses an incomplete Git reference. The maintainer needs GitHub CLI access to update `ViGeng/homebrew-tap`. The script verifies the tag, published archive and checksum before creating or updating `Casks/inout.rb` on the tap's main branch.
4. Review the cask if the script reports concurrent changes or a version conflict. Repeating the command for the same verified release leaves the cask unchanged.
