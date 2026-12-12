# In-out

Track one-time and recurring income and expenses on iPhone and Mac.

## Features

- Choose a category, enter an amount and select the currency on the same row. Notes are optional. Older records keep their titles.
- **Transactions** records one-time income and expenses with a date and optional photos.
- **Recurring** uses the same fields for repeating income and expenses such as paychecks, rent and subscriptions. Choose a frequency, start date and optional end date.
- Browse records side by side with their details on Mac. On iPhone, tap a row to see its details.
- Search both lists by category, amount, type, currency, notes or an existing title. Both `12,50` and `12.50` match the same amount.
- Delete a row with a swipe on iPhone or its context menu on Mac.
- Dashboard with monthly income, expenses and balance. The chart spans six calendar months ending at the latest transaction in the selected summary currency.
- Monthly category breakdowns show spending shares using positive category totals. Credits remain in net expenses.
- Open **Dashboard → Exchange Rates** to set a manual exchange rate into your local currency. Each transaction uses the latest rate effective on its date. The app falls back to fixed estimates in `CurrencyConverter.swift`, then shows currencies with no rate separately. Rates are device-local preferences and are excluded from CSV and database snapshots.
- Summary numbers displayed as integers.
- CSV import/export for transactions (photos ignored). Export uses ISO 8601 timestamps. Import supports UTF-8 BOM, quoted multi-line fields and date-only values (YYYY-MM-DD).
  - Use the column order `title,amount,currency,type,category,notes,timestamp`. The header is optional. Quote amounts with a decimal comma, e.g. `"12,34"`. Omit thousands separators.
  - Rows with invalid amounts, timestamps, types or column counts are skipped. The CSV type for an expense is `Outcome`. Blank types default to `Outcome`.
  - Import Settings controls duplicate detection across saved transactions and earlier rows. By default, amount, title, type and currency must match within one minute. Turn all checks off to retain repeated rows.

## Demo Video

![Demo](assets/demo.gif)

## Roadmap

- [ ] **iCloud Sync:** Integrate iCloud synchronization for seamless data access across devices. (Unfortunately, I cannot afford the Apple Developer Program at the moment, so this feature is not implemented yet.)
- [x] **Recurring Transactions:** Generate due transactions on save, launch and return to the foreground. The end date is inclusive.
- [x] **Export/Import:** Implement features to export and import transaction data. The import/export file should be in csv format and ignore all photos (currently).
- [ ] **Improve App Icon:** Enhance the app icon for better visual appeal.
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

The app includes the transaction, photo and subscription schemas from earlier releases. Before migrating an incompatible SQLite store, it creates and checks a snapshot in `Migration Backups` beside the database. If the store cannot open, the app offers a retry and can export the snapshot when one was created. Snapshots contain private transaction data and photo references. The image files remain in the separate Photos folder. Keep both when making a manual backup.

## Tests

GitHub Actions builds the shared `inout` scheme and runs `inoutTests` on macOS and an iPhone simulator for pull requests and pushes to main. You can also start the workflow manually. The iPhone UI tests in Xcode use an in-memory database and check entry, search, recurring income and expenses, and the dashboard.

Run the macOS suite locally with a full Xcode installation.

```sh
xcodebuild test -project inout.xcodeproj -scheme inout -destination 'platform=macOS' -only-testing:inoutTests
```
