//! The extension runtime: Mornye's plugin API on QuickJS.
//!
//! `js/prelude.js` and `js/provider.js` are Mornye's, copied unchanged (see
//! NOTICE). They are each a function taking a `host` object, so the contract
//! this module implements is theirs: a plugin written for Mornye registers
//! through `registerExtension`, and its results are parsed by Mornye's own
//! parser.
//!
//! What sora backs and what it does not:
//!   * `storageEnabled`, `managedConsole` - yes, in-memory plus a log buffer.
//!   * `networkEnabled` - yes, but requests are queued for Dart to send (the
//!     same path the YouTube Music client uses), so the system proxy and
//!     certificates apply and Rust opens no sockets.
//!   * downloads, ffmpeg, auth, files, signed sessions, legacy backend - off.
//!     Mornye's scripts hide those APIs when the flag is absent, so a plugin
//!     sees a host without them instead of a broken one.

use std::collections::HashMap;
use std::sync::{Arc, Mutex};

use rquickjs::{Context, Function, Object, Runtime, Value};
use serde_json::{Map, Value as Json};

use super::manifest::ExtensionManifest;

/// One HTTP call a plugin asked for, for Dart to perform.
#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub struct PendingRequest {
    pub url: String,
    pub method: String,
    pub body: String,
    pub headers: Vec<(String, String)>,
    pub user_agent: String,
}

#[derive(Debug, thiserror::Error)]
pub enum RuntimeError {
    #[error("javascript error: {0}")]
    Js(String),
    #[error("the extension never called registerExtension")]
    NotRegistered,
    #[error("extension has no {0} function")]
    NoFunction(String),
}

/// Everything the host keeps for one loaded extension.
#[derive(Default)]
pub struct HostState {
    /// `storage.get/set/remove`, and `credentials.*` under a separate key space.
    pub storage: HashMap<String, String>,
    pub credentials: HashMap<String, String>,
    /// `console.log` and `log.*`, newest last, capped so a loop cannot grow it
    /// without bound.
    pub logs: Vec<String>,
    /// Requests the plugin made, in order.
    pub requests: Vec<PendingRequest>,
    /// Replies Dart has already provided, keyed by request index.
    pub replies: HashMap<usize, String>,
}

const LOG_CAPACITY: usize = 200;

impl HostState {
    fn log(&mut self, line: String) {
        if self.logs.len() >= LOG_CAPACITY {
            self.logs.remove(0);
        }
        self.logs.push(line);
    }
}

/// A loaded extension: its manifest, its QuickJS context and its host state.
pub struct Extension {
    pub manifest: ExtensionManifest,
    state: Arc<Mutex<HostState>>,
    context: Context,
    _runtime: Runtime,
}

fn js_err(e: impl std::fmt::Display) -> RuntimeError {
    RuntimeError::Js(e.to_string())
}

/// JSON-quote a string the way Go's encoder does, for `host.quoteJSON`.
fn quote_json(value: &str) -> String {
    Json::String(value.to_owned()).to_string()
}

/// Go's int conversion, as Mornye's `providerInteger` expects: truncate, and
/// saturate at the native width rather than wrapping.
fn provider_integer(value: f64, wide: bool) -> i64 {
    if !value.is_finite() {
        return 0;
    }
    let truncated = value.trunc();
    let max = if wide { i64::MAX as f64 } else { i32::MAX as f64 };
    let min = if wide { i64::MIN as f64 } else { i32::MIN as f64 };
    truncated.clamp(min, max) as i64
}

impl Extension {
    /// Load a manifest and its script, running the plugin's top-level code.
    pub fn load(manifest_json: &str, script: &str) -> Result<Self, RuntimeError> {
        let manifest = ExtensionManifest::parse(manifest_json)
            .map_err(|e| RuntimeError::Js(e.to_string()))?;
        let runtime = Runtime::new().map_err(js_err)?;
        // A plugin cannot be allowed to exhaust the device: QuickJS enforces
        // these itself, so a runaway script fails rather than taking the app
        // down with it.
        runtime.set_memory_limit(64 * 1024 * 1024);
        runtime.set_max_stack_size(1024 * 1024);
        let context = Context::full(&runtime).map_err(js_err)?;
        let state = Arc::new(Mutex::new(HostState::default()));

        context
            .with(|ctx| -> Result<(), RuntimeError> {
                let host = Object::new(ctx.clone()).map_err(js_err)?;
                install_host(&ctx, &host, &state)?;

                // prelude.js returns the managed API; provider.js takes its
                // helpers. Both are Mornye's, evaluated as expressions.
                let prelude: Function = ctx
                    .eval(include_str!("js/prelude.js"))
                    .map_err(js_err)?;
                let managed: Object = prelude.call((host.clone(),)).map_err(js_err)?;
                let helpers: Value = managed.get("providerHelpers").map_err(js_err)?;
                let provider_fn: Function = ctx
                    .eval(include_str!("js/provider.js"))
                    .map_err(js_err)?;
                let provider: Object = provider_fn
                    .call((host.clone(), helpers))
                    .map_err(js_err)?;

                let globals = ctx.globals();
                globals.set("__sora_managed", managed).map_err(js_err)?;
                globals.set("__sora_provider", provider).map_err(js_err)?;

                // The plugin's own code runs last: it calls registerExtension.
                ctx.eval::<(), _>(script).map_err(js_err)?;
                Ok(())
            })?;

        let loaded = Self {
            manifest,
            state,
            context,
            _runtime: runtime,
        };
        if !loaded.registered()? {
            return Err(RuntimeError::NotRegistered);
        }
        Ok(loaded)
    }

    pub fn registered(&self) -> Result<bool, RuntimeError> {
        self.context.with(|ctx| {
            let managed: Object = ctx.globals().get("__sora_managed").map_err(js_err)?;
            let f: Function = managed.get("registered").map_err(js_err)?;
            f.call::<_, bool>(()).map_err(js_err)
        })
    }

    /// Call one of the plugin's provider methods (`searchTracks`, `getTrack`,
    /// `fetchLyrics`, …) and return Mornye's parsed JSON for it.
    pub fn call(&self, method: &str, args: &[Json]) -> Result<Json, RuntimeError> {
        let args_json = Json::Array(args.to_vec()).to_string();
        let raw = self.context.with(|ctx| -> Result<String, RuntimeError> {
            let globals = ctx.globals();
            let provider: Object = globals.get("__sora_provider").map_err(js_err)?;
            let invoke: Function = provider.get("invoke").map_err(js_err)?;
            let parse: Function = provider.get("parse").map_err(js_err)?;
            // Arguments cross as JSON so the host never builds plugin objects.
            let parsed_args: Value = ctx
                .json_parse(args_json.clone())
                .map_err(js_err)?;
            let result: Value = invoke
                .call((method.to_owned(), parsed_args))
                .map_err(js_err)?;
            if result.is_null() || result.is_undefined() {
                return Err(RuntimeError::NoFunction(method.to_owned()));
            }
            parse
                .call::<_, String>((method.to_owned(), result))
                .map_err(js_err)
        })?;
        let wrapper: Json = serde_json::from_str(&raw).map_err(js_err)?;
        if let Some(err) = wrapper.get("parseError").and_then(Json::as_str) {
            return Err(RuntimeError::Js(err.to_owned()));
        }
        Ok(wrapper.get("value").cloned().unwrap_or(Json::Null))
    }

    /// Requests the plugin made that Dart has not answered yet.
    pub fn pending_requests(&self) -> Vec<PendingRequest> {
        self.state.lock().expect("host state").requests.clone()
    }

    pub fn logs(&self) -> Vec<String> {
        self.state.lock().expect("host state").logs.clone()
    }

    /// Settings the manifest declares, with their defaults, for the UI.
    pub fn settings_defaults(&self) -> Map<String, Json> {
        let mut out = Map::new();
        for setting in &self.manifest.settings {
            out.insert(setting.key.clone(), setting.default.clone());
        }
        out
    }
}

/// Install the `host` functions Mornye's scripts call. Flags that stay absent
/// (downloads, ffmpeg, auth, files, session) hide those APIs from the plugin.
fn install_host<'js>(
    ctx: &rquickjs::Ctx<'js>,
    host: &Object<'js>,
    state: &Arc<Mutex<HostState>>,
) -> Result<(), RuntimeError> {
    host.set("storageEnabled", true).map_err(js_err)?;
    host.set("networkEnabled", true).map_err(js_err)?;
    host.set("managedConsole", true).map_err(js_err)?;

    // --- value helpers -----------------------------------------------------
    host.set(
        "quoteJSON",
        Function::new(ctx.clone(), |value: String| quote_json(&value)).map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "sortKeys",
        Function::new(ctx.clone(), |keys: Vec<String>| {
            let mut keys = keys;
            keys.sort();
            keys
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "providerInteger",
        Function::new(ctx.clone(), |value: f64, wide: bool| {
            provider_integer(value, wide)
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "providerTrim",
        Function::new(ctx.clone(), |value: String| value.trim().to_owned()).map_err(js_err)?,
    )
    .map_err(js_err)?;
    // No Go-style opaque types here: every value is a plain JS value.
    host.set(
        "logOpaqueType",
        Function::new(ctx.clone(), |_value: Value| String::new()).map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "compareStrings",
        Function::new(ctx.clone(), |a: String, b: String| match a.cmp(&b) {
            std::cmp::Ordering::Less => -1i32,
            std::cmp::Ordering::Equal => 0,
            std::cmp::Ordering::Greater => 1,
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "compareDuration",
        Function::new(ctx.clone(), |a: f64, b: f64, tolerance: f64| {
            (a - b).abs() <= tolerance
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "normalizeMatching",
        Function::new(ctx.clone(), |value: String| {
            value.trim().to_lowercase()
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "appVersion",
        Function::new(ctx.clone(), || env!("CARGO_PKG_VERSION").to_owned()).map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "appUserAgent",
        Function::new(ctx.clone(), || {
            format!("sora/{}", env!("CARGO_PKG_VERSION"))
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "randomUserAgent",
        Function::new(ctx.clone(), || {
            format!("sora/{}", env!("CARGO_PKG_VERSION"))
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    // Cancellation and budgets belong to the caller, not the plugin.
    host.set(
        "requestCancelled",
        Function::new(ctx.clone(), || false).map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "downloadCancelled",
        Function::new(ctx.clone(), || false).map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "resolutionRemaining",
        Function::new(ctx.clone(), || 0i64).map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "providerPendingVerification",
        Function::new(ctx.clone(), || Option::<String>::None).map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "providerProgress",
        Function::new(ctx.clone(), |_percent: f64| {}).map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "providerAudioTraits",
        Function::new(ctx.clone(), |_q: Vec<String>, _m: Vec<String>| {
            Vec::<String>::new()
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "sleep",
        // Blocking the plugin thread is worse than ignoring a sleep: the call
        // returns at once and reports that it did not wait.
        Function::new(ctx.clone(), |_ms: f64| true).map_err(js_err)?,
    )
    .map_err(js_err)?;

    // --- text and bytes ----------------------------------------------------
    host.set(
        "encode",
        Function::new(ctx.clone(), |value: String| {
            value.into_bytes().into_iter().map(u32::from).collect::<Vec<u32>>()
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "decode",
        Function::new(ctx.clone(), |bytes: Vec<u8>| {
            String::from_utf8_lossy(&bytes).into_owned()
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "encodeBytes",
        Function::new(ctx.clone(), |bytes: Vec<u8>| {
            Json::Array(bytes.into_iter().map(|b| Json::from(b as u64)).collect()).to_string()
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;

    // --- storage and credentials ------------------------------------------
    let read_state = Arc::clone(state);
    host.set(
        "storageRead",
        Function::new(ctx.clone(), move |credentials: bool, key: String| {
            let guard = read_state.lock().expect("host state");
            let map = if credentials {
                &guard.credentials
            } else {
                &guard.storage
            };
            match map.get(&key) {
                Some(raw) => {
                    let value: Json = serde_json::from_str(raw).unwrap_or(Json::Null);
                    serde_json::json!({ "found": true, "value": value }).to_string()
                }
                None => serde_json::json!({ "found": false }).to_string(),
            }
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    let write_state = Arc::clone(state);
    host.set(
        "storageWrite",
        Function::new(
            ctx.clone(),
            move |credentials: bool, key: String, value: String| {
                let mut guard = write_state.lock().expect("host state");
                let map = if credentials {
                    &mut guard.credentials
                } else {
                    &mut guard.storage
                };
                map.insert(key, value);
                serde_json::json!({ "success": true }).to_string()
            },
        )
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    let remove_state = Arc::clone(state);
    host.set(
        "storageRemove",
        Function::new(ctx.clone(), move |credentials: bool, key: String| {
            let mut guard = remove_state.lock().expect("host state");
            let map = if credentials {
                &mut guard.credentials
            } else {
                &mut guard.storage
            };
            map.remove(&key);
            serde_json::json!({ "success": true }).to_string()
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;

    // --- logging -----------------------------------------------------------
    let log_state = Arc::clone(state);
    host.set(
        "extensionLog",
        Function::new(
            ctx.clone(),
            move |level: String, args: Vec<String>, _count: f64| {
                let line = if level.is_empty() {
                    args.join(" ")
                } else {
                    format!("[{level}] {}", args.join(" "))
                };
                log_state.lock().expect("host state").log(line);
            },
        )
        .map_err(js_err)?,
    )
    .map_err(js_err)?;

    // --- network -----------------------------------------------------------
    // Requests are recorded for Dart to send; nothing here opens a socket.
    host.set(
        "validateURL",
        Function::new(ctx.clone(), |url: String| {
            match super::url::UrlParts::parse(&url) {
                Some(parts) if matches!(parts.scheme.as_str(), "http" | "https") => {
                    Option::<String>::None
                }
                Some(_) => Some("only http and https are allowed".to_owned()),
                None => Some("invalid URL".to_owned()),
            }
        })
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    let request_state = Arc::clone(state);
    host.set(
        "request",
        Function::new(
            ctx.clone(),
            move |url: String,
                  method: String,
                  body: String,
                  headers: HashMap<String, String>,
                  _has_body: bool,
                  user_agent: String,
                  _fetch: bool| {
                let mut guard = request_state.lock().expect("host state");
                let index = guard.requests.len();
                guard.requests.push(PendingRequest {
                    url,
                    method,
                    body,
                    headers: headers.into_iter().collect(),
                    user_agent,
                });
                match guard.replies.get(&index) {
                    Some(reply) => reply.clone(),
                    // Dart answers asynchronously; until then the plugin sees a
                    // plain error rather than a half-built response.
                    None => serde_json::json!({ "error": "request not answered yet" })
                        .to_string(),
                }
            },
        )
        .map_err(js_err)?,
    )
    .map_err(js_err)?;
    host.set(
        "clearCookies",
        Function::new(ctx.clone(), || true).map_err(js_err)?,
    )
    .map_err(js_err)?;

    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    const MANIFEST: &str = r#"{"name":"fixture-search","version":"1.0.0","description":"Search fixture","type":["download_provider"],"permissions":{"storage":true,"network":["api.example.test"]}}"#;

    const PLUGIN: &str = r#"
        registerExtension({
            searchTracks(query) {
                storage.set('last', query);
                return [{id: 't1', name: 'Harbour ' + query, artists: 'Mera Low',
                         album_name: 'Field Recordings', duration_ms: 203000,
                         provider_id: 'fixture-search'}];
            }
        });
    "#;

    #[test]
    fn a_mornye_plugin_registers_and_its_search_parses() {
        let ext = Extension::load(MANIFEST, PLUGIN).expect("plugin loads");
        assert!(ext.registered().unwrap());
        let value = ext
            .call("searchTracks", &[Json::from("Tapes")])
            .expect("search runs");
        let track = &value["tracks"][0];
        assert_eq!(track["name"], "Harbour Tapes");
        assert_eq!(track["artists"], "Mera Low");
    }

    #[test]
    fn a_script_that_never_registers_is_rejected() {
        let err = Extension::load(MANIFEST, "var x = 1;").err().expect("rejected");
        assert!(matches!(err, RuntimeError::NotRegistered));
    }

    #[test]
    fn a_missing_method_is_reported() {
        let ext = Extension::load(MANIFEST, PLUGIN).unwrap();
        assert!(matches!(
            ext.call("getAlbum", &[Json::from("x")]),
            Err(RuntimeError::NoFunction(_))
        ));
    }

    #[test]
    fn provider_integer_saturates_like_go() {
        assert_eq!(provider_integer(3.9, false), 3);
        assert_eq!(provider_integer(1e20, false), i32::MAX as i64);
        assert_eq!(provider_integer(f64::NAN, true), 0);
    }
}
