//! Sora core — every expensive thing the app does.
//!
//! Dart owns the interface and the animations; this crate owns the work that
//! would drop frames if it ran on the UI isolate: provider requests and their
//! JSON parsing, search ranking, stream resolution, the play queue, the byte
//! cache accounting, lyrics parsing and timing lookups.
//!
//! Everything here is plain Rust with no Flutter dependency except the thin
//! `api` module, so the whole core is unit-testable on the host.

pub mod api;
pub mod cache;
/// Mornye's extension (plugin) system; see NOTICE.
pub mod extensions;
/// C ABI used by the Dart app over dart:ffi (lib/bridge/native_core.dart).
pub mod ffi;
pub mod lyrics;
pub mod models;
pub mod providers;
pub mod queue;
#[cfg(test)]
mod queue_order_tests;
pub mod ranking;
pub mod session;
pub mod stream;

// The generated bridge glue (`frb_generated.rs`) is produced by
// `flutter_rust_bridge_codegen generate` and is not checked in; see README.md.
// Nothing in this crate depends on it, so the core stays testable on the host.
