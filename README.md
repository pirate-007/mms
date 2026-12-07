# mms

MMS is an offline personal finance ledger for Android and iOS.

## MVP status

### Implemented

- **Offline transaction history.** Open history from the Home cash-flow card to see saved SQLite income and expense entries, newest first. The Month, Type, and Category filters open from icon-labeled buttons and can be combined. Entries whose category was deleted appear as **Uncategorized**.
- **Transaction editing and deletion.** Long-press an entry to reveal Edit and Delete. The prefilled edit bottom sheet also supports uncategorized entries. Deletion warns that removal is permanent and requires confirmation. Both actions refresh history and Home totals.
- **Monthly cash-flow and spending.** Home shows income, expenses, and net cash flow for the selected month. Expenses can be viewed by day, week, month, or category. The day view includes dates with zero spending.

### Open

- Manually verify the ledger on Android and iOS devices.

### Verification

Host-side widget tests cover transaction history, monthly totals, and daily spending, including an empty leap-year February.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
