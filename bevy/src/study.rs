//! SPEC_V2 output: STUDY_ lines, the complete panic text, engine and wgpu errors.
use std::sync::Mutex;

use bevy::log::tracing::{
    field::{Field, Visit},
    Event, Level, Subscriber,
};
use bevy::log::tracing_subscriber::{layer::Context, Layer};
use bevy::log::BoxedLayer;
use bevy::prelude::App;

/// Longest text put behind a STUDY_ prefix, so that a whole logcat line stays below 900 characters.
const MAX_TEXT: usize = 700;

/// What Bevy said about the present mode it really got (it logs this only when it had to fall back).
pub static PRESENT_MODE: Mutex<Option<String>> = Mutex::new(None);

/// One line to logcat (tag STUDY), written synchronously: a line is out before a crash can lose it.
/// Desktop: stdout.
pub fn line(s: &str) {
    #[cfg(target_os = "android")]
    {
        #[link(name = "log")]
        unsafe extern "C" {
            fn __android_log_write(prio: i32, tag: *const libc::c_char, text: *const libc::c_char) -> i32;
        }
        let text = std::ffi::CString::new(s.replace('\0', " ")).unwrap_or_default();
        // 4 = ANDROID_LOG_INFO
        unsafe { __android_log_write(4, c"STUDY".as_ptr(), text.as_ptr()) };
    }
    #[cfg(not(target_os = "android"))]
    {
        println!("{s}");
    }
}

/// Splits at MAX_TEXT characters; no part starts or ends with a space, so joining the parts loses nothing.
pub fn parts(text: &str, max: usize) -> Vec<String> {
    let chars: Vec<char> = text.chars().collect();
    let mut out = Vec::new();
    let mut i = 0;
    while i < chars.len() {
        let mut end = (i + max).min(chars.len());
        while end < chars.len() && end > i + 1 && (chars[end - 1] == ' ' || chars[end] == ' ') {
            end -= 1;
        }
        out.push(chars[i..end].iter().collect());
        i = end;
    }
    out
}

/// The complete text, line by line, every logcat line with the prefix.
pub fn error(text: &str) {
    for l in text.lines().filter(|l| !l.trim().is_empty()) {
        for p in parts(l, MAX_TEXT) {
            line(&format!("STUDY_ERROR {p}"));
        }
    }
}

pub fn install_panic_hook() {
    let previous = std::panic::take_hook();
    std::panic::set_hook(Box::new(move |info| {
        let thread = std::thread::current();
        // PanicHookInfo's text is "panicked at <file>:<line>:<column>:\n<message>".
        error(&format!("thread '{}' {info}", thread.name().unwrap_or("<unnamed>")));
        previous(info);
    }));
}

pub fn emit_result(minute: u32, json: &str) {
    let parts = parts(json, MAX_TEXT);
    for (i, p) in parts.iter().enumerate() {
        line(&format!("STUDY_RESULT {minute} {}/{} {p}", i + 1, parts.len()));
    }
}

#[derive(Default)]
struct Message(String);

impl Visit for Message {
    fn record_debug(&mut self, field: &Field, value: &dyn std::fmt::Debug) {
        use std::fmt::Write;
        if field.name() == "message" {
            let _ = write!(self.0, "{value:?}");
        } else if !field.name().starts_with("log.") {
            let _ = write!(self.0, " {}={value:?}", field.name());
        }
    }
}

/// Every ERROR event (Bevy logs wgpu validation errors and a lost device this way) becomes STUDY_ERROR lines.
struct ErrorLayer;

static SEEN: Mutex<std::collections::BTreeMap<String, u32>> = Mutex::new(std::collections::BTreeMap::new());

impl<S: Subscriber> Layer<S> for ErrorLayer {
    fn on_event(&self, event: &Event<'_>, _ctx: Context<'_, S>) {
        let level = *event.metadata().level();
        if level > Level::INFO {
            return;
        }
        let mut m = Message::default();
        event.record(&mut m);
        if level == Level::ERROR {
            // An error that comes back every frame must not flood the log (and cost frame time).
            let text = format!("{}: {}", event.metadata().target(), m.0);
            let mut seen = SEEN.lock().unwrap();
            let n = seen.entry(text.clone()).or_insert(0u32);
            *n += 1;
            match *n {
                1..=3 => error(&text),
                4 => error(&format!("(muted from now on, seen 4 times) {text}")),
                _ => {}
            }
        } else if m.0.starts_with("PresentMode ") {
            *PRESENT_MODE.lock().unwrap() = Some(m.0);
        }
    }
}

pub fn log_layer(_app: &mut App) -> Option<BoxedLayer> {
    Some(Box::new(ErrorLayer))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parts_join_to_the_same_text() {
        let text = "a bc  def é ghi ".repeat(300) + "end";
        let p = parts(&text, 700);
        assert_eq!(p.concat(), text);
        assert!(p.len() > 5);
        for (i, s) in p.iter().enumerate() {
            assert!(s.chars().count() <= 700);
            assert!((i == 0 || !s.starts_with(' ')) && !s.ends_with(' '), "part {i}");
        }
    }
}
