//! desk-installer: bundled inside Desk for Mac. Puts Desk for iPhone on the user's iPhone,
//! signed with their own Apple ID. It talks to the Mac app in JSON lines:
//!
//!   desk-installer install <Desk.ipa> [udid]
//!     stdin, first line:   {"apple_id": "...", "password": "..."}
//!     stdout events:       {"event":"status","text":"..."}
//!                          {"event":"device","udid":"...","usb":true}
//!                          {"event":"progress","value":0.42}
//!                          {"event":"code","to":"your devices"}   (waits for a reply on stdin)
//!                          {"event":"done","udid":"...","version":"1.0.0","build":"1"}
//!                          {"event":"error","message":"..."}
//!     stdin, after "code": {"code":"123456"}  or  {"resend":true}  or  {"devices":true}
//!
//!   desk-installer devices        {"devices":[{"udid","name","usb"}]}
//!   desk-installer info <ipa>     {"name","version","build","bundle_id","size"}

mod core;

use std::io::{BufRead, Write};
use std::path::PathBuf;
use std::sync::Arc;

use serde::Deserialize;
use serde_json::{Value, json};

#[derive(Deserialize)]
struct Login {
    apple_id: String,
    password: String,
}

fn emit(v: Value) {
    let mut out = std::io::stdout().lock();
    let _ = writeln!(out, "{v}");
    let _ = out.flush();
}

fn fail(message: impl std::fmt::Display) -> ! {
    emit(json!({"event": "error", "message": message.to_string()}));
    std::process::exit(1);
}

#[tokio::main]
async fn main() {
    let _ = rustls::crypto::ring::default_provider().install_default();
    // Details go to stderr; the app only reads the JSON lines on stdout.
    let _ = tracing::subscriber::set_global_default(
        tracing_subscriber::FmtSubscriber::builder()
            .with_writer(std::io::stderr)
            .with_max_level(tracing::Level::INFO)
            .finish(),
    );

    let args: Vec<String> = std::env::args().skip(1).collect();
    match args.first().map(String::as_str) {
        Some("info") => {
            let Some(ipa) = args.get(1) else { fail("Usage: info <ipa>") };
            match core::app_info(&PathBuf::from(ipa)) {
                Ok(v) => emit(v),
                Err(e) => fail(e),
            }
        }
        Some("devices") => match core::devices().await {
            Ok(v) => emit(v),
            Err(e) => fail(e),
        },
        Some("install") => {
            let Some(ipa) = args.get(1) else { fail("No app file given.") };
            if let Err(e) = isideload::init() {
                fail(format!("Couldn't start: {e}"));
            }
            // Read stdin on its own thread: the first line is the login, later lines are replies.
            let (tx, rx) = tokio::sync::mpsc::unbounded_channel::<String>();
            let (login_tx, login_rx) = tokio::sync::oneshot::channel::<String>();
            std::thread::spawn(move || {
                let mut lines = std::io::stdin().lock().lines();
                let first = lines.next().and_then(Result::ok).unwrap_or_default();
                let _ = login_tx.send(first);
                for line in lines.map_while(Result::ok) {
                    if tx.send(line).is_err() {
                        break;
                    }
                }
            });
            let login: Login =
                serde_json::from_str(&login_rx.await.unwrap_or_default()).unwrap_or_else(|_| fail("Missing Apple ID."));
            let result = core::install(
                PathBuf::from(ipa),
                login.apple_id,
                login.password,
                args.get(2).cloned(),
                Arc::new(emit),
                Arc::new(tokio::sync::Mutex::new(rx)),
            )
            .await;
            if let Err(message) = result {
                fail(message);
            }
        }
        _ => fail("Usage: desk-installer install <ipa> [udid] | devices | info <ipa>"),
    }
}
