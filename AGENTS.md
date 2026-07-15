# MindMetric architecture rules

MindMetric is an Android-first, local-first Flutter app. Riverpod owns application state, go_router owns navigation, and Material 3 owns the visual system.

## Structure and naming

- Put app startup and routing in `lib/app/`.
- Put reusable, domain-neutral code in `lib/core/`.
- Keep benchmark lifecycle and result rules in `lib/benchmark_engine/`.
- Keep each benchmark and product area isolated under `lib/features/<feature>/`.
- Use `snake_case.dart` filenames and `PascalCase` public types.
- Prefer small immutable Dart classes and `const` constructors. Avoid code generation unless it is clearly justified.
- Widgets render state and dispatch intents; business logic belongs in application/domain layers.

## Testing

Tests must run fully offline. Add unit tests for engine and repositories, and widget tests for user-visible flows. Run `dart format .`, `flutter analyze`, and `flutter test` before handoff.

## Module boundaries

Benchmark activities must not share feature-specific UI or state. Use the reusable benchmark engine for lifecycle and result handling. During isolated module work, do not refactor unrelated files.
