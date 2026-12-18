//! Signs Desk for iPhone with the user's own Apple ID and installs it on the iPhone this Mac can
//! reach through usbmuxd (by cable, or over Wi-Fi once that's been switched on).
//!
//! Adapted from Sideload's engine, keeping only what installing one known app needs.

use std::io::Read;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use idevice::{
    IdeviceService,
    lockdown::LockdownClient,
    provider::IdeviceProvider,
    usbmuxd::{Connection, UsbmuxdAddr, UsbmuxdConnection, UsbmuxdDevice},
};
use isideload::{
    anisette::remote_v3::RemoteV3AnisetteProvider,
    auth::apple_account::{AppleAccount, TwoFactorCallbackParams, TwoFactorCallbackResponse},
    dev::developer_session::DeveloperSession,
    sideload::{SideloaderBuilder, TeamSelection, builder::MaxCertsBehavior},
    util::{
        callbacks::{ExtensionsBehaviorCallbackBox, MaxCertsCallbackBox},
        keyring_storage::KeyringStorage,
    },
};
use serde::Deserialize;
use serde_json::{Value, json};
use tokio::sync::{Mutex, mpsc};

/// The only app this installer puts on an iPhone.
pub const DESK_BUNDLE_ID: &str = "app.desk.remote";
const LABEL: &str = "Desk";

#[derive(Deserialize, Default)]
pub struct CodeReply {
    pub code: Option<String>,
    #[serde(default)]
    pub resend: bool,
    #[serde(default)]
    pub devices: bool,
}

/// Replies the person gives while the install runs (the code Apple sends).
pub type Replies = Arc<Mutex<mpsc::UnboundedReceiver<String>>>;
pub type Emit = Arc<dyn Fn(Value) + Send + Sync>;

/// The iPhones this Mac can reach right now, cable first. Never asks the iPhone anything that
/// would pop up a dialog.
pub async fn devices() -> Result<Value, String> {
    let mut usbmuxd = UsbmuxdConnection::default()
        .await
        .map_err(|_| "Couldn't ask this Mac which iPhones are connected.".to_string())?;
    let mut list = usbmuxd.get_devices().await.map_err(|e| plain(&e))?;
    list.sort_by_key(|d| !matches!(d.connection_type, Connection::Usb));
    let addr = UsbmuxdAddr::from_env_var().map_err(|e| e.to_string())?;
    let mut out = Vec::new();
    let mut seen = Vec::new();
    for d in &list {
        if seen.contains(&d.udid) {
            continue; // the same iPhone by cable and Wi-Fi
        }
        seen.push(d.udid.clone());
        let name = device_name(&d.to_provider(addr.clone(), LABEL)).await;
        out.push(json!({
            "udid": d.udid,
            "name": name.unwrap_or_else(|| "iPhone".into()),
            "usb": matches!(d.connection_type, Connection::Usb),
        }));
    }
    Ok(json!({ "devices": out }))
}

async fn device_name(provider: &impl IdeviceProvider) -> Option<String> {
    let mut lockdown = LockdownClient::connect(provider).await.ok()?;
    let v = lockdown.get_value(Some("DeviceName"), None).await.ok()?;
    v.as_string().map(str::to_string)
}

/// Picks the iPhone to install on: the one with `udid` if given, else the first by cable,
/// else the first over Wi-Fi.
fn pick<'a>(devices: &'a [UsbmuxdDevice], udid: Option<&str>) -> Option<&'a UsbmuxdDevice> {
    if let Some(u) = udid {
        let same: Vec<_> = devices.iter().filter(|d| d.udid == u).collect();
        return same.iter().find(|d| matches!(d.connection_type, Connection::Usb)).or(same.first()).copied();
    }
    devices.iter().find(|d| matches!(d.connection_type, Connection::Usb)).or_else(|| devices.first())
}

/// Runs one install. Every step is reported through `emit` as a JSON event:
/// `status`, `progress`, `code` (then waits for a reply), and finally `done`.
/// An error comes back as the message to show.
pub async fn install(
    ipa: PathBuf,
    apple_id: String,
    password: String,
    udid: Option<String>,
    emit: Emit,
    replies: Replies,
) -> Result<(), String> {
    let status = |text: &str| emit(json!({"event": "status", "text": text}));
    let info = app_info(&ipa)?;
    if info["bundle_id"] != DESK_BUNDLE_ID {
        return Err("This file isn't Desk for iPhone.".into());
    }

    // Find the iPhone first, so nobody signs in only to learn it can't be reached.
    status("Looking for your iPhone…");
    let mut usbmuxd = UsbmuxdConnection::default()
        .await
        .map_err(|_| "Couldn't talk to your iPhone. Connect it with a cable and unlock it.".to_string())?;
    let devices = usbmuxd.get_devices().await.map_err(|e| {
        format!("Couldn't see which iPhones are connected. Unplug the iPhone, plug it back in and try again. ({})", plain(&e))
    })?;
    let device = pick(&devices, udid.as_deref()).ok_or(
        "This Mac can't see your iPhone. Plug it in with a cable that carries data (some cables only charge) and unlock it. Tap Trust if the iPhone asks.",
    )?;
    let over_usb = matches!(device.connection_type, Connection::Usb);
    let addr = UsbmuxdAddr::from_env_var().map_err(|e| format!("Couldn't reach your iPhone: {e}"))?;
    let provider = device.to_provider(addr, LABEL);
    emit(json!({"event": "device", "udid": device.udid, "usb": over_usb}));

    sign_and_install(&provider, ipa, apple_id, password, emit.clone(), replies).await?;
    // After a cable install, let the iPhone be found over Wi-Fi too (Finder's "Show this iPhone
    // when on Wi-Fi"), so weekly renewals and updates don't need the cable.
    if over_usb {
        let _ = enable_wifi(&provider).await;
    }
    emit(json!({"event": "done", "udid": device.udid, "version": info["version"], "build": info["build"]}));
    Ok(())
}

async fn sign_and_install(
    provider: &impl IdeviceProvider,
    ipa: PathBuf,
    apple_id: String,
    password: String,
    emit: Emit,
    replies: Replies,
) -> Result<(), String> {
    emit(json!({"event": "status", "text": "Signing in to your Apple ID…"}));
    let ask_emit = emit.clone();
    let ask_code = async |params: TwoFactorCallbackParams| {
        let to = if params.sms {
            params
                .numbers
                .iter()
                .find(|n| Some(n.id) == params.selected_number_id)
                .map(|n| n.number_with_dial_code.clone())
                .unwrap_or_else(|| "your phone".to_string())
        } else {
            "your Apple devices".to_string()
        };
        ask_emit(json!({"event": "code", "to": to, "retry": params.unknown}));
        let line = replies.lock().await.recv().await.unwrap_or_default();
        let reply: CodeReply = serde_json::from_str(&line).unwrap_or_default();
        if reply.devices {
            return Ok(TwoFactorCallbackResponse::SendToDevices);
        }
        if reply.resend && !params.unknown {
            return Ok(TwoFactorCallbackResponse::ResendCode);
        }
        Ok(TwoFactorCallbackResponse::SubmitCode(reply.code.unwrap_or_default().trim().to_string()))
    };
    let anisette = RemoteV3AnisetteProvider::default()
        .map_err(|e| format!("Couldn't start Apple sign-in: {e}"))?
        .set_serial_number("2".to_string());
    let mut account = AppleAccount::builder(&apple_id)
        .anisette_provider(anisette)
        .login(&password, ask_code)
        .await
        .map_err(|e| format!("Apple ID sign-in failed. Check your email and password. ({})", plain(&e)))?;

    emit(json!({"event": "status", "text": "Preparing your free developer certificate…"}));
    let dev_session = DeveloperSession::from_account(&mut account)
        .await
        .map_err(|e| format!("Couldn't set up signing with this Apple ID: {}", plain(&e)))?;

    // One button, no questions: use the first team, and make room for a new certificate if
    // Apple's limit is reached.
    let mut sideloader =
        SideloaderBuilder::<MaxCertsCallbackBox, ExtensionsBehaviorCallbackBox>::new(dev_session, apple_id.clone())
            .team_selection(TeamSelection::First)
            .max_certs_behavior(MaxCertsBehavior::Revoke)
            .storage(Box::new(KeyringStorage::new("Desk".to_string())))
            .machine_name("Desk".to_string())
            .build();

    emit(json!({"event": "status", "text": "Signing Desk and putting it on your iPhone…"}));
    let progress_emit = emit.clone();
    let progress = move |p: f32| {
        progress_emit(json!({"event": "progress", "value": p}));
        std::future::ready(())
    };
    sideloader
        .install_app(provider, ipa, false, Some(progress), None)
        .await
        .map(|_| ())
        .map_err(|e| install_error(&plain(&e)))
}

/// The first useful line of an error, without file paths or the tree drawing.
pub fn plain(e: &impl std::fmt::Display) -> String {
    let text = e.to_string();
    let lines: Vec<String> = text
        .lines()
        .map(|l| l.trim_start_matches(|c: char| c.is_whitespace() || "│├└╰─●|-".contains(c)).trim().to_string())
        .filter(|l| !l.is_empty() && !l.contains(".rs:") && !l.starts_with('/'))
        .collect();
    let mut seen: Vec<String> = Vec::new();
    for l in lines {
        if !seen.contains(&l) {
            seen.push(l);
        }
    }
    seen.into_iter().take(3).collect::<Vec<_>>().join(": ")
}

/// What an install failure means, in words a person can act on.
fn install_error(detail: &str) -> String {
    let d = detail.to_lowercase();
    if d.contains("does not have pairing file") {
        format!("This Mac is no longer paired with your iPhone. Unplug the iPhone, plug it back in, unlock it and tap Trust, then try again. ({detail})")
    } else if d.contains("lockdown session") || d.contains("socket") {
        format!("The iPhone stopped the connection. Plug it in with a cable, unlock it and try again. ({detail})")
    } else if d.contains("app id") {
        format!("Apple's limit on apps for this Apple ID was reached. A free Apple ID can have 3 apps and register 10 a week. Remove an app installed this way, or wait a few days. ({detail})")
    } else {
        format!("Install didn't finish. ({detail})")
    }
}

/// Turns on the iPhone's Wi-Fi connections. Best effort: a failure here never affects the install.
async fn enable_wifi(provider: &impl IdeviceProvider) -> Result<(), idevice::IdeviceError> {
    let mut lockdown = LockdownClient::connect(provider).await?;
    let pairing = provider.get_pairing_file().await?;
    lockdown.start_session(&pairing).await?;
    lockdown
        .set_value("EnableWifiConnections", true.into(), Some("com.apple.mobile.wireless_lockdown"))
        .await
}

/// An app file's name, version, build and bundle ID.
pub fn app_info(ipa: &Path) -> Result<Value, String> {
    let mut archive = zip::ZipArchive::new(std::fs::File::open(ipa).map_err(|_| "The Desk app file couldn't be found.".to_string())?)
        .map_err(|_| "The Desk app file is damaged. It will be downloaded again.".to_string())?;
    let names: Vec<String> = archive.file_names().map(str::to_string).collect();
    // The main app: "Payload/<name>.app/Info.plist", not one nested inside it.
    let info_name = names
        .iter()
        .find(|n| {
            n.strip_prefix("Payload/")
                .and_then(|rest| rest.split_once(".app/"))
                .is_some_and(|(app, file)| !app.contains('/') && file == "Info.plist")
        })
        .ok_or("No app inside this file.")?
        .clone();
    let mut bytes = Vec::new();
    archive.by_name(&info_name).map_err(|e| e.to_string())?.read_to_end(&mut bytes).map_err(|e| e.to_string())?;
    let plist = plist::Value::from_reader(std::io::Cursor::new(bytes)).map_err(|e| e.to_string())?;
    let dict = plist.as_dictionary().ok_or("Unreadable app information.")?;
    let text = |key: &str| dict.get(key).and_then(|v| v.as_string()).map(str::to_string).unwrap_or_default();
    Ok(json!({
        "name": text("CFBundleDisplayName"),
        "version": text("CFBundleShortVersionString"),
        "build": text("CFBundleVersion"),
        "bundle_id": text("CFBundleIdentifier"),
        "size": std::fs::metadata(ipa).map(|m| m.len()).unwrap_or(0),
    }))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;

    fn ipa_with(id: &str, version: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("desk-installer-test-{id}"));
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join("Desk.ipa");
        let mut d = plist::Dictionary::new();
        d.insert("CFBundleIdentifier".into(), plist::Value::String(id.into()));
        d.insert("CFBundleDisplayName".into(), plist::Value::String("Desk".into()));
        d.insert("CFBundleShortVersionString".into(), plist::Value::String(version.into()));
        d.insert("CFBundleVersion".into(), plist::Value::String("7".into()));
        let mut info = Vec::new();
        plist::Value::Dictionary(d).to_writer_binary(&mut info).unwrap();
        let mut zip = zip::ZipWriter::new(std::fs::File::create(&path).unwrap());
        let opts = zip::write::SimpleFileOptions::default();
        zip.start_file("Payload/Desk.app/Info.plist", opts).unwrap();
        zip.write_all(&info).unwrap();
        zip.start_file("Payload/Desk.app/Frameworks/X.framework/Info.plist", opts).unwrap();
        zip.write_all(b"not this one").unwrap();
        zip.finish().unwrap();
        path
    }

    #[test]
    fn reads_desk_version_and_bundle_id() {
        let info = app_info(&ipa_with(DESK_BUNDLE_ID, "1.2.0")).unwrap();
        assert_eq!(info["bundle_id"], DESK_BUNDLE_ID);
        assert_eq!(info["version"], "1.2.0");
        assert_eq!(info["build"], "7");
        assert_eq!(info["name"], "Desk");
    }

    #[tokio::test]
    async fn refuses_any_app_but_desk() {
        let (_tx, rx) = mpsc::unbounded_channel();
        let err = install(
            ipa_with("com.example.other", "1.0"),
            "a@b.c".into(),
            "x".into(),
            None,
            Arc::new(|_| {}),
            Arc::new(Mutex::new(rx)),
        )
        .await
        .unwrap_err();
        assert_eq!(err, "This file isn't Desk for iPhone.");
    }

    #[test]
    fn errors_come_out_plain() {
        let raw = "Failed to start lockdown session\n├ /Users/runner/.cargo/registry/src/x/isideload-0.5.2/src/util/device.rs:25\n│\n● device socket io failed";
        assert_eq!(plain(&raw), "Failed to start lockdown session: device socket io failed");
        assert!(install_error(&plain(&raw)).starts_with("The iPhone stopped the connection."));
    }
}
