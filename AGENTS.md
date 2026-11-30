# Repository Guidelines

## Project Definition

`mms` tracks personal income, expenses, and monthly cash flow in one ledger. Separate accounts and category budgets are deferred.

- **Transactions** — Add, edit, and delete income and expenses. Record an amount, date, and category for each entry, with an optional note.
- **Transaction history** — List entries newest first and filter by month, category, or transaction type.
- **Monthly overview** — Show total income, total expenses, and net cash flow for the selected month. Break down expenses by category.
- **Local storage** — Keep data on the device between sessions. Use a single currency and allow access without signing in.

## Project Structure

`mms` is a Flutter application. The entry point and current Material UI live in `lib/main.dart`. Put shared Dart code under `lib/` and Flutter tests under `test/`. The `android/`, `ios/`, `linux/`, `macos/`, `web/`, and `windows/` directories contain platform runners and configuration. Platform icons live alongside their runners, for example in `web/icons/` and `ios/Runner/Assets.xcassets/`. Declare any shared Flutter assets in `pubspec.yaml`.

## Build, Test, and Development Commands

Run these commands from the repository root with a Flutter SDK that includes Dart compatible with the `^3.13.5` constraint in `pubspec.yaml`.

- `flutter pub get` resolves the project's dependencies.
- `flutter devices` lists available targets. `flutter run -d <device-id>` starts the app on the selected target.
- `flutter build web` creates a release build in `build/web/`.
- `dart format lib test` formats Dart source and tests.
- `flutter analyze` checks Dart code against `analysis_options.yaml`, which includes `flutter_lints`.
- `flutter test` runs the Flutter test suite. Use `flutter test test/widget_test.dart` to run the existing smoke test alone.

## Coding Style and Naming

Use two-space indentation and let `dart format` handle layout. Use `snake_case.dart` for filenames, `UpperCamelCase` for types, and `lowerCamelCase` for functions and variables. Prefix private identifiers with `_` and use `const` constructors where applicable.

## Testing Guidelines

Use `flutter_test` and name test files `*_test.dart`. Give tests behavior-focused descriptions. The existing widget smoke test verifies that tapping the counter button increments the displayed value. Update the relevant tests when behavior changes. `flutter test --coverage` generates local coverage data. The repository defines no minimum coverage threshold.

## Commits and Pull Requests

Git history contains only `initial commit`. Use short, descriptive commit subjects. In pull requests, summarize the change, report the commands run and their results, link any related issue, and include screenshots for visible UI changes.
