# Changelog

## 2026-12-20 23:15 CET | One-click installation on macOS

The goal was to build and open the current working copy in one step, whether or not inout was already installed.

`Install.command` now verifies a local Release build before replacing an existing app or installing it in the user's Applications folder. The README describes both the Finder workflow and the optional installation without launch.

Temporary installations confirmed that the script updates renamed copies and preserves the previous app when a build fails. A separate test app verified that the installer can quit and relaunch an app without interrupting the active inout session.

## 2026-12-20 23:16 CET | Dashboard layout on macOS

The goal was to keep the tabs and search field in place when switching to Dashboard. All three Mac tabs now share a sidebar layout. Dashboard opens with the latest matching month and shows the selected month's spending by category below the six-month chart.

All 28 macOS tests passed, including a new regression test for the tab and search field positions. The controls stayed aligned at window widths of 800 and 900 points. The iOS app compiled with its existing navigation.

## 2026-12-20 23:38 CET | Refunds and reimbursements for issue #1

The plan was to track money owed on deposits and advances without counting it as spending. Purchases now share the same dated payment history, including partial returns and corrections. Refunds reduce the original month's expenses using the original exchange rate. Transactions filters outstanding reimbursements, Dashboard totals them by currency, and CSV transfers preserve the history.

All 35 macOS XCTest cases and the four database migration cases passed. A separate Mac window check verified the outstanding filter and saved the prefilled balance on a partial refund. The iOS app compiled. The new Mac development build started and created a migration snapshot.

## 2026-12-20 23:50 CET | Local sample data verification

The goal was to verify partial and full returns after restarting the app. Seven sample transactions and six linked repayments survived the restart. The sample ledger data stays outside the repository.

## 2026-12-20 23:56 CET | Adaptive app icon for issue #4

The goal was to make income and expenses recognizable at small sizes. The icon now pairs a green incoming arrow with a blue outgoing arrow. Xcode compiled both platform catalogs with light, dark and tinted renditions. The fallback Mac icon was checked at 16 pixels.

## 2026-12-20 23:57 CET | Asset tracking for issue #2

The plan was to track holdings across accounts without mixing currencies. Assets now shows dated values and category shares for each account and the whole portfolio. All 38 Mac tests and four migration cases passed on the feature branch. An iPhone simulator test in the combined app exposed a missing sheet. After the fix, the test created a bank account and a holding and verified 125.50 USD in the portfolio.

## 2026-12-20 23:57 CET | Append-only ledger for issue #3

The plan was to preserve edits and rebuild current records without reading the whole history for each query. The UI and background importer now save versioned events alongside their current records. All 39 Mac tests and five SQLite migration cases passed on this branch. The tests cover failed saves, incompatible versions and replay after a 2,000-row import.

## 2026-12-20 23:58 CET | Homebrew CI for issue #5

The plan was to follow the existing ViGeng tap workflow. Tagged builds now publish verified Mac archives, and a separate maintainer command updates the cask after checking the published assets. A local universal app passed packaging, signature and checksum checks. Mock requests covered first publication, reruns and conflicts. The hosted jobs have not run, and the remote tap remains unchanged.

## 2026-12-21 00:03 CET | Combined build and cross-branch migrations

The plan was to let a database from either feature branch open in the combined app. The integration build includes both earlier schemas. Event creation now uses the current context's model so that an upgrade can load two models with the same event class.

The Mac suite passed 43 tests, and the iPhone simulator passed 42. Each platform also passed seven SQLite migration cases. The iPhone UI test added an account and a holding and verified the portfolio total. Swift lint passed on the new source files and tests.

The combined Release build passed local packaging and signature checks for both Mac architectures. A simulated tap update produced the same cask as the packaging script, skipped a duplicate and rejected a corrupted archive. GitHub Actions and the live tap were not changed remotely.

## 2026-12-21 00:22 CET | Disposable sample sessions and CSV regression tests for issue #7

The plan was to define expected results in tests and make the same datasets available for manual checks. The first tests exposed pending Core Data changes after a rejected repayment history. The importer now discards those changes while preserving an existing draft.

`Samples.command` and the **inout Samples** scheme open an in-memory ledger with recurring charges and dated holdings. The import menu offers two CSV files and a generated batch of 10,000 transactions. The README lists the expected totals and duplicate counts.

The Mac suite passed 50 tests, and the iPhone simulator passed 49. Both passed seven SQLite migration cases. The new iPhone UI test imported Household, checked the outstanding deposit and verified that a relaunch removed the import. The Mac launcher started a separate app with both CSVs. Swift lint passed on the changed lines.

## 2026-12-21 00:54 CET | A varied 1,000-transaction sample ledger

The plan was to make the dashboard useful immediately and keep the sample notice clear of the search field. The starting ledger now has 105 income entries, 868 expenses and 27 reimbursable payments. It includes 11 recurring schedules and six currencies. The optional stress import adds 10,000 rows. Mac windows reserve space for all four tabs and show the live count at the bottom of the sidebar.

The Mac suite passed 52 tests, and the iPhone simulator passed 51. Each passed seven migration cases. The iPhone UI test verified the count before import, after import and after relaunch. The Mac layout test switched tabs at 800 points, and the sample window was checked in dark and light appearances. Swift lint passed on the changed lines.

## 2026-12-21 01:35 CET | Transactions and schedules share one editor

The plan was to use the detail column for new entries on wide screens and preserve the same form on compact devices. Transactions now contains Activity, Outstanding and Schedules. A draft survives selection changes. The repeat setting controls whether saving creates a single entry or a plan with its due entries.

Generated entries link to their source by kind and ledger ID. The links survive replay and retain their IDs after a plan is deleted. CSV imports and earlier records with no source remain unclassified. The model bundle includes the preceding combined schema for migration. The sample ledger shows all three source filters and keeps the original count of 1,000 transactions.

The iPhone simulator passed 62 tests and both targeted UI tests. The wide iPad simulator passed its draft test. The Mac automation service timed out, so an isolated host ran all 63 XCTest cases successfully, including the window layout checks. AppKit still reports a table delegate reentrancy warning when the sample list first appears in the window test. Swift formatting checks passed on changed lines in 25 files. The standalone Mac sample passed signature verification and launched with its own bundle identifier.

## 2026-12-21 02:04 CET | Integration of the Transactions update

The plan was to bring the reviewed two-column layout into local `main` by fast-forwarding from `dd02515`. Both checkouts shared that base. I verified the existing test reports and reran the formatting checks. The archived Core Data model matches the previous schema with class generation disabled.

## 2026-12-21 02:20 CET | In-out 1.1.0

The plan was to release the combined transaction editor and sample sessions for Mac and keep the iPhone app on the same source revision. The app now reports version 1.1.0 and build 2. Source archives omit temporary exports and Xcode user settings. Tagged builds prepare a draft so the maintainer can inspect the exact ZIP before publishing it. The tap updater now uses the maintainer’s personal Git identity.

The versioned build passed 64 tests on macOS and 62 on the iPhone simulator, including Swift Testing. The first simulator was busy before tests could start, so the iOS suite ran on a second simulator. The draft workflow and Homebrew updater passed offline tests for repeat runs and invalid checksums. The development build installed earlier on two iPhones still reports 1.0.

## 2026-12-21 02:32 CET | Release tag verification

The plan was to finish publishing the tested build without moving v1.1.0. GitHub rejected the draft job’s shortened tag reference after both platform suites and the cask checks passed. The workflow and tap updater now resolve the full reference under `refs/tags/`.

The public release uses the original CI archive from commit `1534597`. The reviewed draft, public ZIP and Homebrew cask match SHA-256 `b993ea9507fbcb143954b73d67198a9710b03045673f48d7f39e2210c4d74e62`. The two architecture signatures passed verification. The local and GitHub source archives contained the same 109 files.

## 2026-12-21 02:41 CET | Reimbursable expenses and iPhone search

The plan was to simplify entry, open Transactions at launch and make the whole ledger searchable from the iPhone tab bar. A one-time expense now has a Reimbursable switch that also works when editing an existing record. Outstanding turns it on by default. The stored types, CSV format and repayment history remain compatible.

The original tab order stays in place. On iPhones running iOS 26 or later, the search button opens grouped results across the ledger. Monthly results use the same rates as Dashboard. Other layouts keep their local search fields.

The Mac suite passed 68 tests. The iPhone simulator passed the unit suite and four targeted interface tests across separate runs. The iPad simulator passed its draft retention test. A screenshot exposed an overlap between the sample notice and the first search group. The notice now has its own row, and the new layout check passed. Swift lint passed on the changed lines in 21 files.

## 2026-12-22 04:11 CET | Local monthly spending and window verification

The plan was to share the dashboard's arithmetic with a read-only query for one calendar month. The Core Data adapter limits the purchase dates and preloads their refunds. The value calculation uses the supplied calendar and local rates. The result contains only the month, time zone and net totals by currency.

The baseline Mac window test also missed toolbar clicks when its application was inactive. The test now sends both mouse events directly to its sample window. It still checks that the editor opens beside the schedules table without a sheet.

The focused window test passed four times. All 70 Mac unit tests passed, including the new month boundary, refund and output checks. The Swift changes passed formatting checks.

## 2026-12-22 04:13 CET | Reviewable transaction input and iPhone Shortcuts

The plan was to accept a transaction from another client without bypassing the editor. The shared input prepares optional fields using local currency and category choices. New Expense and New Income open a one-time draft. Requests wait behind existing sheets and drafts. Canceling does not create an item or ledger event.

The combined changes passed 74 Mac tests and 76 iPhone simulator tests. The simulator tests called both intents and verified presentation before and after the app had a window. The build contained both shortcut actions. A physical device and invocation through Siri or the system Shortcuts app remain unverified.

## 2026-12-22 04:28 CET | Confirm the shortcut reached its editor

A hosted iPhone test saw an empty queue before it could find the cold-start editor. The plan was to make delivery depend on the receiving window. Only an attached view in the active key window can offer a draft. The queue retains the request until the matching editor appears. A late callback from another draft cannot remove it.

The presentation tests now use a dedicated window and wait for dismissal before teardown. Five focused tests passed three times each. The full iPhone simulator suite passed all 77 tests.
