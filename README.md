# Baseline

Baseline is a polished, game-like personal performance benchmarking app. Short activities will measure reaction speed, memory, attention, self-control, timing, rhythm, and consistency. It makes no medical, diagnostic, IQ, or guaranteed brain-training claims.

## Current architecture

The app is Android-first and local-first. `lib/app` contains bootstrap, root composition, and routes. `lib/core` contains shared theme and widgets. `lib/benchmark_engine` is reserved for reusable benchmark lifecycle and result logic. Product modules live under `lib/features`, with tests under `test/`. Local persistence will use SQLite and preferences.

## Local setup

Install Flutter, then run:

```sh
flutter pub get
flutter run
```

## Module development workflow

Create a feature module under `lib/features/<name>` with domain, application, presentation, and data boundaries as needed. Keep activities independent, use the benchmark engine for shared lifecycle behavior, add offline tests, and run formatting, analysis, and tests before handoff. Do not refactor unrelated files.
