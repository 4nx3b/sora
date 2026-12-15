// Copied from mornyeapp/Mornye (rust_backend/crates/extensions/src/storage.rs (valid_extension_id only)).
// Copyright 2026 zarzet. SPDX-License-Identifier: LGPL-3.0-only
// Used in sora (GPL-3.0-or-later) under LGPL-3.0; see NOTICE.

pub(crate) fn valid_extension_id(id: &str) -> bool {
    (1..=128).contains(&id.len())
        && (id.as_bytes()[0].is_ascii_lowercase() || id.as_bytes()[0].is_ascii_digit())
        && id.bytes().all(|byte| {
            byte.is_ascii_lowercase() || byte.is_ascii_digit() || b"._-".contains(&byte)
        })
}
