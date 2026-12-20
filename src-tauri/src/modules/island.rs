//! The Swift host attaches the existing Mini and console WKWebViews to the island; Tauri
//! retains ownership of the WebView, its event channel and the account store.
use std::{
    ffi::{c_char, c_void, CString},
    sync::{
        atomic::{AtomicBool, Ordering},
        OnceLock,
    },
};
use tauri::{AppHandle, Emitter, Manager};

use super::tray;

static APP: OnceLock<AppHandle> = OnceLock::new();
static DOCKED: AtomicBool = AtomicBool::new(false);
static ENABLED: AtomicBool = AtomicBool::new(false);

// Entry points in macos/Island/IslandHost.swift. All calls into Swift run on
// AppKit's main thread. The WKWebView is owned by the persistent Mini window.
extern "C" {
    fn ag_install(
        window: *mut c_void,
        refresh: extern "C" fn(),
        pinned: extern "C" fn() -> bool,
        set_pinned: extern "C" fn(bool),
        docked: extern "C" fn(bool),
        detach: extern "C" fn(),
    ) -> bool;
    fn ag_show_console(window: *mut c_void) -> bool;
    fn ag_return_console();
    fn ag_preference(enabled: i32) -> bool;
    fn ag_summary(summary: *const c_char);
    fn ag_toggle();
    fn ag_dismiss();
}

extern "C" fn refresh() {
    if let Some(app) = APP.get() {
        let _ = app.emit_to("mini", "tray://show-mini-view", true);
    }
}

extern "C" fn pinned() -> bool {
    tray::is_mini_view_pinned()
}

// Swift owns the island's lifetime. Mirror native pin changes and explicit
// dismissal to the existing Mini control, including while its WebView is hidden.
extern "C" fn set_pinned(value: bool) {
    tray::set_mini_view_pinned(value);
    if let Some(app) = APP.get() {
        let _ = app.emit_to("mini", "island://pin-changed", value);
    }
}

extern "C" fn docked(value: bool) {
    DOCKED.store(value, Ordering::Release);
    if let Some(app) = APP.get() {
        let _ = app.emit_to("main", "island://console-docked", value);
    }
}

extern "C" fn detach() {
    if let Some(app) = APP.get() {
        let handle = app.clone();
        super::lightweight::defer_on_main_thread(app, move || {
            let _ = super::lightweight::exit_lightweight_mode(&handle);
            let _ = handle.emit("tray://show-window", ());
        });
    }
}

#[tauri::command]
pub fn is_console_docked() -> bool {
    DOCKED.load(Ordering::Acquire)
}

/// Only the explicit Mini → console action docks the main view. External
/// activations and a visible main window retain their normal window behavior.
pub fn open_console(app: &AppHandle) -> bool {
    if !is_island_attached() {
        return false;
    }
    let rebuild = app.get_webview_window("main").is_none();
    let Ok(main) = super::lightweight::ensure_main_window(app) else {
        return false;
    };
    let Ok(native) = main.ns_window() else {
        return false;
    };
    if !unsafe { ag_show_console(native) } {
        return false;
    }
    if rebuild {
        // main.tsx normally brings its own window forward after the first paint.
        super::startup_quiet::arm();
    }
    let _ = app.emit("tray://show-window", ());
    true
}

pub fn return_console() {
    if is_console_docked() {
        unsafe { ag_return_console() }
    }
}

/// Called on the UI thread after the two Tauri windows have been created.
/// A missing Mini or failed attachment falls back to the full console.
pub fn install(app: &AppHandle) -> bool {
    if APP.get().is_some() {
        return is_island_attached();
    }
    let Some(window) = app.get_webview_window("mini") else {
        return false;
    };
    let Ok(ns_window) = window.ns_window() else {
        return false;
    };
    if APP.set(app.clone()).is_err() {
        return false;
    }
    let enabled = unsafe { ag_install(ns_window, refresh, pinned, set_pinned, docked, detach) };
    ENABLED.store(enabled, Ordering::Release);
    tray::update_tray_menus(app);
    enabled
}

pub fn update_summary(summary: Option<&str>) {
    let summary = CString::new(summary.unwrap_or_default()).unwrap_or_default();
    unsafe { ag_summary(summary.as_ptr()) }
}

pub fn toggle(app: &AppHandle) {
    let _ = app.run_on_main_thread(|| unsafe { ag_toggle() });
}

pub fn dismiss(app: &AppHandle) {
    let _ = app.run_on_main_thread(|| unsafe { ag_dismiss() });
}

#[tauri::command]
pub fn is_island_attached() -> bool {
    ENABLED.load(Ordering::Acquire)
}

#[tauri::command]
pub async fn island_preference(app: AppHandle, enabled: Option<bool>) -> Result<bool, String> {
    let Some(value) = enabled else {
        return Ok(is_island_attached());
    };
    let (tx, rx) = tokio::sync::oneshot::channel();
    let handle = app.clone();
    app.run_on_main_thread(move || {
        if value && tray::is_mini_view_active() {
            tray::hide_mini_window(&handle);
        }
        let actual = unsafe { ag_preference(i32::from(value)) };
        ENABLED.store(actual, Ordering::Release);
        let _ = handle.emit_to("mini", "tray://show-mini-view", actual);
        let _ = tx.send(actual);
    })
    .map_err(|e| e.to_string())?;
    match rx.await.map_err(|e| e.to_string())? {
        actual if actual == value => Ok(actual),
        _ => Err("Could not attach the Antigravity Mini WebView".into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn native_pin_and_mini_use_the_same_state() {
        let original = pinned();
        set_pinned(true);
        assert!(tray::is_mini_view_pinned());
        tray::set_mini_view_pinned(false);
        assert!(!pinned());
        set_pinned(false);
        assert!(!tray::is_mini_view_pinned());
        set_pinned(original);
    }
}
