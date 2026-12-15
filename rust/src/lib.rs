//! Sora core — every expensive thing the app does.
//!
//! Dart owns the interface and the animations; this crate owns the work that
//! would drop frames if it ran on the UI isolate: provider requests and their
//! JSON parsing, search ranking, stream resolution, the play queue, the byte
//! cache accounting, lyrics parsing and timing lookups.
//!
//! Everything here is plain Rust with no Flutter dependency except the thin
//! `api` module, so the whole core is unit-testable on the host.

/// The Audio Lab's pure signal half: loudness, true peak and spectrum from
/// decoded PCM (FEATURES.md, "Audio Lab").
pub mod analysis;
pub mod api;
/// AutoEq preset parsing: a Parametric/graphic EQ result reduced to the
/// equalizer's own bands (FEATURES.md, "AutoEq presets").
pub mod autoeq;
pub mod cache;
/// Mornye's extension (plugin) system; see NOTICE.
pub mod extensions;
/// C ABI used by the Dart app over dart:ffi (lib/bridge/native_core.dart).
pub mod ffi;
pub mod lyrics;
/// Lyric source clients beyond LRCLIB: KuGou, Musixmatch and Genius
/// (FEATURES.md, Lyrics).
pub mod lyrics_sources;
pub mod models;
pub mod preload;
pub mod providers;
pub mod queue;
#[cfg(test)]
mod queue_order_tests;
pub mod ranking;
/// Container remux for the export path: WebM/Opus to Ogg, FLAC-in-MP4 to FLAC
/// (FEATURES.md, "Opus/FLAC remux").
pub mod remux;
pub mod session;
pub mod stream;
/// MP4 metadata (ilst) writing, for downloads exported with their tags
/// (FEATURES.md, "Downloads + export with tags").
pub mod tags;

// The generated bridge glue (`frb_generated.rs`) is produced by
// `flutter_rust_bridge_codegen generate` and is not checked in; see README.md.
// Nothing in this crate depends on it, so the core stays testable on the host.
