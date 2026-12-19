use std::path::{Path, PathBuf};
use std::time::Duration;

use serde_json::{json, Value};

use crate::text::{clip, is_uuid, js_str, js_trim, js_trim_end};

fn read_json(file: &Path) -> Option<Value> {
    serde_json::from_str(&std::fs::read_to_string(file).ok()?).ok()
}

fn truthy(v: Option<&Value>) -> bool {
    crate::input::truthy(v)
}

fn env(name: &str) -> Option<String> {
    std::env::var(name).ok().filter(|v| !v.is_empty())
}

pub const OTHERS_WAIT: Duration = Duration::from_secs(5);

pub fn others_text(project: &Path, host: &str, session: &str, wait: Duration) -> String {
    let opened_as = if host == "omp" { "pi" } else { host };
    let body = json!({
        "host": host,
        "session": session,
        "artifacts": crate::subs::opened(project, opened_as, session),
    });
    crate::turn::ask_hub(project, "/api/agent/v1/session-changes", &body, wait)
        .and_then(|reply| reply.get("text")?.as_str().map(str::to_string))
        .unwrap_or_default()
}

pub fn credentials_path(home: &Path) -> PathBuf {
    env("XDG_CONFIG_HOME").map(PathBuf::from).unwrap_or_else(|| home.join(".config")).join("ryugi/credentials.json")
}

fn read_text(file: &Path) -> String {
    std::fs::read_to_string(file).map(|t| js_trim(&t).to_string()).unwrap_or_default()
}

fn remember(file: &Path, value: &str) {
    let _ = std::fs::write(file, format!("{value}\n"));
}

pub(crate) fn sha16(text: &str) -> String {
    use sha2::{Digest, Sha256};
    Sha256::digest(text.as_bytes()).iter().take(8).map(|b| format!("{b:02x}")).collect()
}

fn auto_publish_context(project: &str, session_id: &str, launcher: &str) -> String {
    let state = crate::paths::artifacts_root(Path::new(project)).join(".state");
    let home = crate::paths::home().unwrap_or_default();
    let credentials = credentials_path(&home);
    let token = read_json(&credentials).and_then(|c| c.get("token").and_then(Value::as_str).map(str::to_string));
    let settings = read_json(&credentials.with_file_name("config.json")).unwrap_or(Value::Null);
    let auto = settings.get("autoPublish").and_then(Value::as_bool);
    let mut lines = Vec::new();
    let sign_in_file = state.join("auto-publish-sign-in");
    let seen = token.as_deref().map(sha16).unwrap_or_else(|| "signed-out".into());
    let previous = read_text(&sign_in_file);
    if previous != seen {
        remember(&sign_in_file, &seen);
        if let (false, Some(_), Some(on)) = (previous.is_empty(), &token, auto) {
            lines.push(format!(
                "Your human partner just signed in to Ryugi Cloud; auto-publish is {}. Tell them in one line, in their language, and that they can change it any time from Settings (their avatar at the top right of the artifact list) or with `node \"{launcher}\" config --auto-publish on|off`.",
                if on { "on: when your turn ends, artifacts changed during it are published as private copies they can open from another device" } else { "off" }
            ));
        }
    }
    let asked_file = state.join("auto-publish-asked");
    if token.is_some() && auto.is_none() && read_text(&asked_file) != session_id {
        remember(&asked_file, session_id);
        lines.push("Ryugi auto-publish is not decided yet. Ask your human partner once, in their language: when your turn ends, artifacts changed during it can be published automatically as private copies on Ryugi Cloud, so they can open them from another device (only they can see them; ryugi.innei.dev lists them when signed in). Nothing is published until they answer.".into());
        lines.push(format!("Then run `node \"{launcher}\" config --auto-publish on` or `node \"{launcher}\" config --auto-publish off` with their answer."));
    }
    let notice = read_json(&state.join("auto-publish.json")).and_then(|v| v.get("notice").cloned());
    let notified_file = state.join("auto-publish-notified");
    if let Some(notice) = notice.filter(|n| truthy(Some(n))) {
        if let Some(id) = notice.get("id").and_then(Value::as_str) {
            if read_text(&notified_file) != id {
                remember(&notified_file, id);
                let message = clip(&js_str(notice.get("message")), 200);
                match notice.get("kind").and_then(Value::as_str) {
                    Some("signed-out") => lines.push(format!(
                        "Ryugi auto-publish paused: the Ryugi Cloud sign-in expired. Tell your human partner and offer to sign in again with `node \"{launcher}\" publish --login --format brief --project-dir \"{project}\"`."
                    )),
                    Some("failing") => lines.push(format!(
                        "Ryugi auto-publish could not publish {message}. It keeps retrying. Tell your human partner, and fix the artifact's warnings if there are any."
                    )),
                    Some("cap") => match notice.get("upgradeUrl").and_then(Value::as_str) {
                        Some(url) => lines.push(format!(
                            "Ryugi Cloud refused a new cloud copy: {message} Existing copies still update. Tell your human partner they can upgrade at {}.",
                            clip(url, 200)
                        )),
                        None => lines.push(format!(
                            "Ryugi auto-publish could not create a new cloud copy ({message}). Existing copies still update. Tell your human partner; they can delete old copies with `node \"{launcher}\" publish --list --format brief --project-dir \"{project}\"` and `--delete <cloud-id>`."
                        )),
                    },
                    _ => {}
                }
            }
        }
    }
    lines.join("\n")
}

pub fn launcher() -> String {
    let root = env("RYUGI_PLUGIN_ROOT").map(PathBuf::from).or_else(|| {
        let exe = std::env::current_exe().ok()?;
        exe.ancestors().nth(4).map(Path::to_path_buf)
    });
    root.unwrap_or_default().join("skills/artifacts/app/ryugi.cjs").to_string_lossy().into_owned()
}

fn spawn_antigravity_watch(project: &str, session: &str) {
    crate::start::spawn_detached(
        &["watch", "antigravity"],
        Path::new(project),
        &[("ANTIGRAVITY_CONVERSATION_ID", session)],
        json!({"conversationId": session, "cwd": project}).to_string().as_bytes(),
    );
}

pub fn run(args: &[String]) {
    let input = crate::input::read_stdin(Duration::from_secs(10))
        .and_then(|b| serde_json::from_slice::<Value>(&b).ok())
        .filter(Value::is_object)
        .unwrap_or_else(|| json!({}));
    let agy = input.get("hookEventName").and_then(Value::as_str) == Some("PreInvocation")
        || ((env("ANTIGRAVITY_AGENT").is_some() || env("PLUGIN_ROOT").is_some() || env("PLUGIN_DATA").is_some())
            && env("CLAUDE_PROJECT_DIR").is_none()
            && env("CLAUDE_PLUGIN_ROOT").is_none()
            && env("CURSOR_PLUGIN_ROOT").is_none()
            && input.get("hook_event_name").is_none());
    let empty = || {
        if agy {
            println!("{{}}");
        }
    };
    if agy && input.get("invocationNum").and_then(Value::as_f64).is_some_and(|n| n > 0.0) {
        return println!("{{}}");
    }
    let raw_cwd = crate::input::nonempty(&input, "cwd")
        .or_else(|| input.get("workspacePaths")?.get(0)?.as_str())
        .map(PathBuf::from)
        .unwrap_or_else(|| std::env::current_dir().unwrap_or_default());
    let session = match (args.get(1).filter(|a| !a.is_empty()), args.first().filter(|a| !a.is_empty())) {
        (Some(s), _) => Some(PathBuf::from(s)),
        (None, Some(p)) => Some(PathBuf::from(p)),
        (None, None) => std::fs::canonicalize(&raw_cwd).ok(),
    };
    let Some(session) = session else { return empty() };
    let project = match args.first().filter(|a| !a.is_empty()) {
        Some(p) => PathBuf::from(p),
        None => match crate::paths::project_root(&session) {
            Some(p) => p,
            None => return empty(),
        },
    };
    let project_text = project.to_string_lossy().into_owned();
    let root = crate::paths::artifacts_root(&project);
    let state = root.join(".state");
    let raw_session = crate::input::nonempty(&input, "session_id")
        .or_else(|| crate::input::nonempty(&input, "conversationId"))
        .unwrap_or("");
    let session_id = if is_uuid(raw_session) {
        Some(raw_session.to_string())
    } else {
        env("ANTIGRAVITY_CONVERSATION_ID").or_else(|| env("CLAUDE_CODE_SESSION_ID"))
    };
    if agy && env("ANTIGRAVITY_LS_ADDRESS").is_some() && crate::paths::has_store(&project) {
        if let Some(id) = session_id.as_deref().filter(|s| is_uuid(s)) {
            spawn_antigravity_watch(&project_text, id);
        }
    }
    if agy && !state.join("server-info").exists() {
        return println!("{{}}");
    }
    let launcher = launcher();
    let auto_publish = auto_publish_context(
        &project_text,
        session_id.as_deref().filter(|s| !s.is_empty()).unwrap_or(raw_session),
        &launcher,
    );
    let host = match env("RYUGI_HOOK_HOST").as_deref() {
        Some("pi") => "pi",
        Some("omp") => "omp",
        _ if agy => "antigravity",
        _ => "claude",
    };
    let changes = session_id
        .as_deref()
        .filter(|id| is_uuid(id))
        .map(|id| others_text(&project, host, id, OTHERS_WAIT))
        .unwrap_or_default();
    let sections: Vec<String> = [changes, auto_publish].into_iter().filter(|r| !r.is_empty()).collect();
    if sections.is_empty() {
        return empty();
    }
    let text = format!("{}\n", sections.join("\n\n"));
    if agy {
        let out = json!({"injectSteps": [{"systemMessage": {"systemMessage": js_trim_end(&text)}}]});
        println!("{}", crate::evidence::js_stringify(&out));
    } else {
        print!("{text}");
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn hub_at(t: &crate::testdir::TestDir, port: u16) {
        t.write(
            ".ryugi/artifacts/.state/server-info",
            &format!(r#"{{"type":"server-started","url":"http://127.0.0.1:{port}/?key=k"}}"#),
        );
    }

    #[test]
    fn the_hub_is_asked_what_others_changed_for_this_session() {
        let t = crate::testdir::TestDir::new("context-others");
        let (port, rx) = crate::http::tests::serve_once(
            b"HTTP/1.1 200 OK\r\nContent-Length: 66\r\n\r\n{\"text\":\"Changed by others since you last looked:\\nartboard/home\"}",
        );
        hub_at(&t, port);
        let got = others_text(t.path(), "claude", "9d2b7c11-5e3f-4a8b-8c6d-1a2b3c4d5e6f", OTHERS_WAIT);
        assert_eq!(got, "Changed by others since you last looked:\nartboard/home");
        let request = String::from_utf8(rx.recv_timeout(Duration::from_secs(2)).unwrap()).unwrap();
        assert!(request.starts_with("POST /api/agent/v1/session-changes?key=k "), "{request}");
        assert!(request.contains(r#""host":"claude""#), "{request}");
        assert!(request.contains(r#""session":"9d2b7c11-5e3f-4a8b-8c6d-1a2b3c4d5e6f""#), "{request}");
        assert!(request.contains(r#""artifacts":[]"#), "{request}");
    }

    #[test]
    fn a_hub_without_the_endpoint_adds_nothing() {
        let t = crate::testdir::TestDir::new("context-old-hub");
        let (port, _rx) = crate::http::tests::serve_once(b"HTTP/1.1 404 Not Found\r\nContent-Length: 2\r\n\r\n{}");
        hub_at(&t, port);
        assert_eq!(others_text(t.path(), "claude", "9d2b7c11-5e3f-4a8b-8c6d-1a2b3c4d5e6f", OTHERS_WAIT), "");
    }
}
