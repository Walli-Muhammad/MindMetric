# MindMetric

MindMetric is a polished, game-like personal performance benchmarking app. Short activities measure reaction speed, memory, attention, self-control, timing, rhythm, and consistency. It makes no medical, diagnostic, IQ, or guaranteed brain-training claims.

## Current architecture

The app is Android-first and local-first. `lib/app` contains bootstrap, root composition, routing, onboarding, and persisted theme state. `lib/core` contains shared services, theme, widgets, and privacy-safe share cards. `lib/benchmark_engine` owns reusable benchmark lifecycle and result logic. Product modules live under `lib/features`, with tests under `test/`. SQLite stores benchmark and Daily Circuit history; shared preferences store lightweight settings and streak state. Progress analytics use robust personal-history statistics and never global percentiles.

## Local setup

Install Flutter, then run:

```sh
flutter pub get
flutter run
```

## Module development workflow

Create a feature module under `lib/features/<name>` with domain, application, presentation, and data boundaries as needed. Keep activities independent, use the benchmark engine for shared lifecycle behavior, add offline tests, and run formatting, analysis, and tests before handoff. Do not refactor unrelated files.
