# SimpleStockWidget

**Your watchlist on the home screen.** A clean Android home-screen widget for stocks, ETFs, indices and crypto: price and day change at a glance, a reload button in the corner, and a full chart with volume tools one tap away.

**[🌐 Landing page & product video](https://sphaerox.github.io/SimpleStockWidget/)** · **[⬇ Download the latest APK](https://github.com/SphaeroX/SimpleStockWidget/releases/latest)**

<a href="https://sphaerox.github.io/SimpleStockWidget/#video"><img src="website/assets/brag.jpg" alt="Watch the 20-second product video" width="640"></a>

▶ [Watch the 20-second product video](https://sphaerox.github.io/SimpleStockWidget/#video) ([MP4](website/assets/brag.mp4))

<p>
  <img src="website/assets/widget.png" alt="Home-screen widget (rendered with sample data) showing NVDA, msci world, DAX, BTC-EUR and more with price and day change" width="420">
  &nbsp;
  <img src="docs/images/chart_volumen.png" alt="Chart view with volume panel, VWAP, volume profile and OBV" width="220">
</p>

> **Personal project.** SimpleStockWidget is a private tool. It is not on the Play Store and the app UI is in German. Quotes come from Yahoo Finance's unofficial public endpoints. The project has no affiliation with Yahoo and gives no investment advice.

## Features

**Widget**
- Two-column list of name · price · day change, in green or red. It reflows to one, two or three columns depending on the widget size.
- Header shows `Letzter Abruf: 22:48 Mi.` (last fetch time and weekday). The reload button on the right refreshes in the background without opening the app.
- Follows the system light/dark theme.
- Sort order: manual (watchlist order), name A–Z, gainers first, losers first.
- Shows notices for a closed market, stale data and fetch errors. The last good data stays visible.
- Tap a row to open its chart.

**Watchlist**
- Search by name or ticker and add stocks, ETFs, indices and crypto. Remove and reorder entries.
- Custom display names, e.g. `msci world` instead of `IWDA.L`.
- Display currency (EUR, USD, GBP, CHF or the original currency): set globally, overridable per entry. FX conversion is automatic.
- Change shown as percent, absolute amount or both: set globally, overridable per entry.
- Automatic background refresh every 15, 30 or 60 minutes (WorkManager).

**Chart view**
- Ranges: 7 days, 30 days, 90 days, 1 year, max, or a custom date range.
- Overlays: MA20 / MA50 / MA200, EMA20, Bollinger Bands, golden/death cross markers, RSI 14.
- Volume tools: last-day volume vs. 20-day average, turnover, volume panel with outlier markers (≥ 2× Ø20), OBV, VWAP and a volume profile with point of control and 70 % value area.

## Install

1. Download `app-universal-release.apk` (or the `arm64` build for modern phones) from the [latest release](https://github.com/SphaeroX/SimpleStockWidget/releases/latest).
2. Open it on your Android phone and allow installing from this source.
3. Add a few symbols in the app, then long-press your home screen → *Widgets* → **SimpleStockWidget**.

Releases are signed with a fixed key, so new versions install over old ones and keep your watchlist and settings.

## How it works

```
Flutter app (Dart, Riverpod)                       Native widget (Kotlin, Jetpack Glance)
┌──────────────────────────────────────────┐       ┌──────────────────────────────┐
│ watchlist + settings                     │       │ reads the payload            │
│ → Yahoo quotes + FX                      │  ───► │ renders rows, header, colors │
│ → convert · format · sort                │ home_ │ reload → background callback │
│ → finished payload (strings + direction) │ widget│ tap row → chart deep link    │
└──────────────────────────────────────────┘       └──────────────────────────────┘
```

All logic for quotes, currencies and formatting lives in Dart and is unit-tested. The native widget only draws the finished payload. The app, the widget's reload button and the background worker all run the same refresh flow. Quote data sits behind a `QuoteProvider` interface, so the data source can be swapped out.

More detail: [docs/architecture.md](docs/architecture.md) (German).

## Development

Requirements: Flutter stable (3.50+) and the Android SDK. iOS is planned but not built yet.

```bash
flutter pub get
flutter test tests/                              # Dart tests (they live in tests/, not test/)
(cd android && ./gradlew :app:testDebugUnitTest) # Kotlin widget-logic tests
flutter analyze
dart format lib tests
flutter build apk --debug
```

The project is developed test-first. Network calls in tests use recorded Yahoo fixtures under `tests/fixtures/`. Contributor and agent rules are in [AGENTS.md](AGENTS.md). The roadmap is in [Roadmap/](Roadmap/).

**CI:** GitHub Actions checks formatting, runs analysis and the Dart and Kotlin tests, and builds the release APKs on every push and pull request. When `pubspec.yaml` has a version without a tag, CI publishes a GitHub release.

**Landing page:** the static site in [`website/`](website/) is deployed to GitHub Pages by [`.github/workflows/pages.yml`](.github/workflows/pages.yml).

## Status

| Platform | Status |
|---|---|
| Android | ✅ Complete: widget, reload, background refresh, chart view |
| iOS (17+) | ⏸ Planned: SwiftUI + WidgetKit, needs a Mac or macOS CI |
