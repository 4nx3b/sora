# Sora

A music player: **Flutter** for the interface and the motion, **Rust** for
everything expensive. The two are joined with
[flutter_rust_bridge](https://docs.rs/flutter_rust_bridge/latest/flutter_rust_bridge/)
and cargokit, so the Rust core builds as part of the normal Flutter build.

The visual language — palette, type, spacing, radii, motion — is taken from
[4nx3b/Vercel-Website](https://github.com/4nx3b/Vercel-Website) and written down
in [DESIGN.md](DESIGN.md). Both of that site's themes ship: the light drafting
paper and the night edition, frosted in both.

## Where the work happens

| | |
|---|---|
| `rust/src/providers.rs` | Provider requests and response parsing (InnerTube / YouTube Music, and the registry the other providers plug into). |
| `rust/src/ranking.rs` | Search scoring, cross-provider dedupe and ordering. |
| `rust/src/queue.rs` | Queue, seeded shuffle, repeat, history. |
| `rust/src/stream.rs` | Audio format selection and chunk planning (bounded read-ahead). |
| `rust/src/cache.rs` | Byte-cache accounting: LRU with a budget, downloads pinned. |
| `rust/src/lyrics.rs` | LRC parsing and the per-frame active-line lookup. |
| `rust/src/api.rs` | The only surface Dart may call. |
| `lib/design/` | Tokens, both themes, frosted surfaces, the motion pieces. |
| `lib/ui/`, `lib/screens/` | The interface, built from those tokens. |

Dart never does per-frame string work or list scanning: timecodes, ranking and
lyric lookups all come from Rust.

## Running the checks

```sh
# Rust core — 57 tests, no Flutter or Android SDK needed
cd rust && cargo test

# Dart
flutter pub get
flutter analyze
flutter test
```

## Building

```sh
# Once, after changing rust/src/api.rs:
cargo install flutter_rust_bridge_codegen --version 2.11.1
flutter_rust_bridge_codegen generate

flutter build apk --debug
```

`flutter_rust_bridge_codegen` writes `lib/bridge/frb_generated.dart` and
`rust/src/frb_generated.rs`. Neither is committed. Until the codegen has run,
`SoraCore` answers from an in-memory fallback so the interface still builds and
runs — useful for working on the UI, but it holds no catalogue.

## Fonts

The design calls for Instrument Serif, Geist and Geist Mono. They are not
redistributed here; drop the `.ttf` files into `assets/fonts/` using the names
in `pubspec.yaml`. Without them the theme falls back to a serif/sans stack.

## State of the work

The Rust core is complete and tested. The Flutter interface is complete as
written but **has not been compiled**: it was authored in an environment with no
room for the Flutter SDK, so `flutter analyze`, `flutter test` and the APK build
run in CI (`.github/workflows/ci.yml`) rather than locally. Expect to fix small
analyzer findings on the first run.

The audio sink (`just_audio` / `audio_service`) and the HTTP calls that feed
`ingest_search_results` are declared but not yet wired to the platform: the
request building, parsing, ranking, queueing and cache policy they depend on are
all in place and tested.

The catalogue shown on screen is placeholder data (`lib/data/sample_catalogue.dart`):
original titles and artists, with key art drawn in CSS-equivalent `CustomPaint`
rather than fetched.
