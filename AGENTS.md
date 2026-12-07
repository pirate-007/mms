# Repository Guidelines

## Project Definition

`mms` tracks personal income, expenses, and monthly cash flow in one ledger. Separate accounts and category budgets are deferred.

- **Transactions** — Add, edit, and delete income and expenses. Record an amount, date, and category for each entry, with an optional note.
- **Transaction history** — List entries newest first and filter by month, category, or transaction type.
- **Monthly overview** — Show total income, total expenses, and net cash flow for the selected month. Break down expenses by category.
- **Local storage** — Keep data on the device between sessions. Use a single currency and allow access without signing in.

## Project Structure

`mms` is a Flutter application. The entry point is `lib/main.dart` and screens live in `lib/pages/`. Put shared Dart code under `lib/` and Flutter tests under `test/`. The `android/` and `ios/` directories contain the supported platform runners and their configuration. Declare any shared Flutter assets in `pubspec.yaml`.

## Supported Platforms

Android and iOS are the only MVP targets. Focus feature development, platform configuration, and device verification on those two platforms. Defer web and desktop support and verification until the project scope changes.

## Returning After a Break

When the user starts or resumes a conversation about this project after a break, open with a brief recap of what has been completed, what remains open, and the next step. Base the recap on the available conversation, repository history, working tree, and any saved handoff.


## Build, Test, and Development Commands

Run these commands from the repository root with a Flutter SDK that includes Dart compatible with the `^3.13.5` constraint in `pubspec.yaml`.

- `flutter pub get` resolves the project's dependencies.
- `flutter devices` lists available devices. `flutter run -d <device-id>` starts the app on the selected Android or iOS device.
- `dart format lib test` formats Dart source and tests.
- `flutter analyze` checks Dart code against `analysis_options.yaml`, which includes `flutter_lints`.
- `flutter test` runs the Flutter test suite. Use `flutter test test/widget_test.dart` to run the existing smoke test alone.

## Coding Style and Naming

Use two-space indentation and let `dart format` handle layout. Use `snake_case.dart` for filenames, `UpperCamelCase` for types, and `lowerCamelCase` for functions and variables. Prefix private identifiers with `_` and use `const` constructors where applicable.

## Testing Guidelines

Run automated checks on the development machine only. Host-side widget tests, unit tests, and static analysis are allowed. Do not run automated tests on an emulator, simulator, or physical device, including automated UI, integration, and restart checks. Keep verification focused to save time and tokens.

Use `flutter_test` and name test files `*_test.dart`. Give tests behavior-focused descriptions. The existing widget smoke test verifies that tapping the counter button increments the displayed value. Update the relevant tests when behavior changes. `flutter test --coverage` generates local coverage data. The repository defines no minimum coverage threshold.

## Commits and Pull Requests

Git history contains only `initial commit`. Use short, descriptive commit subjects. In pull requests, summarize the change, report the commands run and their results, link any related issue, and include screenshots for visible UI changes.
