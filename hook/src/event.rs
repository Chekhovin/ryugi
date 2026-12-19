use std::path::{Path, PathBuf};
use std::time::Duration;

use serde_json::{json, Map, Value};

use crate::input::{nonempty, now_ms, read_stdin_json, str_field, truthy, utf16_len};

const PATH_FIELDS: [&str; 6] = ["file_path", "path", "notebook_path", "Path", "TargetFile", "target_file"];

fn strings<'a>(value: &'a Value, out: &mut Vec<&'a str>) {
    match value {
        Value::String(s) => out.push(s),
        Value::Array(items) => items.iter().for_each(|i| strings(i, out)),
        Value::Object(map) => map.values().for_each(|i| strings(i, out)),
        _ => {}
    }
}

fn patch_files(text: &str, out: &mut Vec<String>) {
    for line in text.split(['\n', '\r', '\u{2028}', '\u{2029}']) {
        let rest = ["*** Add File: ", "*** Update File: ", "*** Delete File: ", "*** Move to: ", "@@:open "]
            .iter()
            .find_map(|p| line.strip_prefix(p));
        if let Some(rest) = rest.filter(|r| !r.is_empty()) {
            out.push(rest.trim_matches(|c: char| c.is_whitespace() || c == '\u{feff}').to_string());
        }
    }
}

pub fn resolve(base: &Path, file: &str) -> PathBuf {
    let joined = if Path::new(file).is_absolute() {
        PathBuf::from(file)
    } else if base.is_absolute() {
        base.join(file)
    } else {
        std::env::current_dir().unwrap_or_default().join(base).join(file)
    };
    let mut out = PathBuf::from("/");
    for part in joined.components() {
        match part {
            std::path::Component::ParentDir => {
                out.pop();
            }
            std::path::Component::Normal(p) => out.push(p),
            _ => {}
        }
    }
    out
}

fn input_cwd(input: &Value) -> Option<&str> {
    nonempty(input, "cwd").or_else(|| input.get("workspacePaths")?.get(0)?.as_str())
}

pub fn paths_of(input: &Value) -> Vec<String> {
    let tool = match input.get("tool_input") {
        Some(t @ (Value::Object(_) | Value::Array(_))) => t,
        _ => match input.get("toolCall").and_then(|c| c.get("args")) {
            Some(a @ (Value::Object(_) | Value::Array(_))) => a,
            _ => return vec![],
        },
    };
    let cwd = input_cwd(input)
        .map(PathBuf::from)
        .unwrap_or_else(|| std::env::current_dir().unwrap_or_default());
    let mut found: Vec<String> = PATH_FIELDS
        .iter()
        .filter_map(|f| tool.get(f).and_then(Value::as_str).map(str::to_string))
        .collect();
    let mut texts = Vec::new();
    strings(tool, &mut texts);
    for text in texts {
        patch_files(text, &mut found);
    }
    let mut seen = std::collections::HashSet::new();
    found
        .iter()
        .map(|f| resolve(&cwd, f).to_string_lossy().into_owned())
        .filter(|p| seen.insert(p.clone()))
        .collect()
}

pub fn event_from(input: &Value, host: &str, at: u64) -> Option<Value> {
    if !input.is_object() {
        return None;
    }
    let session = nonempty(input, "session_id").or_else(|| nonempty(input, "conversationId"))?;
    let raw = nonempty(input, "hook_event_name").or_else(|| nonempty(input, "hookEventName"))?;
    if raw == "PreInvocation" && input.get("invocationNum").and_then(Value::as_f64).is_some_and(|n| n > 0.0) {
        return None;
    }
    let name = if raw == "PreInvocation" { "UserPromptSubmit" } else { raw };
    let host = if host == "antigravity" || (!truthy(input.get("session_id")) && str_field(input, "conversationId").is_some()) {
        "antigravity"
    } else {
        host
    };
    let mut event = Map::new();
    event.insert("host".into(), json!(host));
    event.insert("session".into(), json!(session));
    event.insert("event".into(), json!(name));
    event.insert("at".into(), json!(at));
    if name == "PreToolUse" || name == "PostToolUse" {
        let mut paths = paths_of(input);
        paths.truncate(64);
        event.insert("paths".into(), json!(paths));
        let tool = str_field(input, "tool_name").or_else(|| input.get("toolCall")?.get("name")?.as_str());
        if let Some(tool) = tool.filter(|t| utf16_len(t) <= 64) {
            event.insert("tool".into(), json!(tool));
        }
    }
    Some(Value::Object(event))
}

pub fn agent_pid(lineage: &[crate::subs::Proc]) -> Option<i64> {
    lineage.iter().find(|p| !crate::subs::is_shell(&p.name)).map(|p| p.pid)
}

// A process started from a Rex tab keeps REX_BLOCK after it detaches (a daemon launched there), so the
// variable alone does not mean this agent runs in that tab.
fn is_rex(name: &str) -> bool {
    let n = name.to_ascii_lowercase();
    n.strip_suffix(".exe").unwrap_or(&n) == "rex"
}

pub fn terminal_of(
    env: &dyn Fn(&str) -> Option<String>,
    lineage: &[crate::subs::Proc],
    pid: impl FnOnce() -> Option<i64>,
) -> Option<(Value, i64)> {
    let set = |name: &str| env(name).filter(|v| !v.is_empty());
    let block = set("REX_BLOCK")?;
    lineage.iter().any(|p| is_rex(&p.name)).then_some(())?;
    let pid = pid()?;
    let mut terminal = Map::new();
    terminal.insert("kind".into(), json!("rex"));
    terminal.insert("block".into(), json!(block));
    if let Some(server) = set("REX_SERVER") {
        terminal.insert("server".into(), json!(server));
    }
    Some((Value::Object(terminal), pid))
}

fn add_terminal(event: &mut Value, host: &str) {
    let env = |name: &str| std::env::var(name).ok();
    let lineage = crate::subs::lineage();
    let pid = || match host {
        "claude" => crate::watch::claude_pid().and_then(|p| p.parse().ok()),
        _ => agent_pid(&lineage),
    };
    if let (Some((terminal, pid)), Some(map)) = (terminal_of(&env, &lineage, pid), event.as_object_mut()) {
        map.insert("terminal".into(), terminal);
        map.insert("pid".into(), json!(pid));
    }
}

pub fn run(args: &[String]) {
    let at = now_ms();
    let host = match args.first().map(String::as_str) {
        Some("antigravity") => "antigravity",
        Some("claude") => "claude",
        Some("omp") => "omp",
        Some("pi") => "pi",
        _ => "codex",
    };
    let input = read_stdin_json(Duration::from_secs(1));
    if host == "antigravity" && input.as_ref().and_then(|i| str_field(i, "hookEventName")) != Some("PreToolUse") {
        println!("{{}}");
    }
    let Some(input) = input else { return };
    if host == "claude" {
        if let (Some(pid), Some(session)) = (crate::watch::claude_pid(), str_field(&input, "session_id")) {
            crate::follow::record(&crate::channel::server_home(), &pid, session);
        }
    }
    let Some(mut event) = event_from(&input, host, at) else { return };
    add_terminal(&mut event, host);
    let project = input_cwd(&input)
        .and_then(|c| crate::paths::project_root(Path::new(c)))
        .or_else(|| args.get(1).map(PathBuf::from));
    if let Some(project) = project {
        crate::hub::post_to_server(&crate::paths::hub_project_of(&project), "/api/agent/event", Some(&event));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn apply_patch_files_resolve_against_cwd() {
        let input = json!({
            "cwd": "/repo/packages/app",
            "tool_input": {"command": "*** Begin Patch\n*** Update File: ../../a.html\n*** Add File: src/new.ts\n*** Move to: b.ts \n*** End Patch"}
        });
        assert_eq!(paths_of(&input), vec!["/repo/a.html", "/repo/packages/app/src/new.ts", "/repo/packages/app/b.ts"]);
    }

    #[test]
    fn path_fields_come_first_and_duplicates_drop() {
        let input = json!({
            "cwd": "/r",
            "tool_input": {"edits": ["*** Update File: x"], "file_path": "/r/x", "path": "y"}
        });
        assert_eq!(paths_of(&input), vec!["/r/x", "/r/y"]);
    }

    #[test]
    fn antigravity_args_use_workspace_paths() {
        let input = json!({"workspacePaths": ["/w"], "toolCall": {"name": "edit_file", "args": {"TargetFile": "f"}}});
        assert_eq!(paths_of(&input), vec!["/w/f"]);
    }

    #[test]
    fn events_need_a_session_and_a_name() {
        assert!(event_from(&json!({"session_id": "s"}), "claude", 1).is_none());
        assert!(event_from(&json!({"hook_event_name": "Stop"}), "claude", 1).is_none());
        assert_eq!(
            event_from(&json!({"session_id": "s", "hook_event_name": "Stop"}), "claude", 7).unwrap(),
            json!({"host": "claude", "session": "s", "event": "Stop", "at": 7})
        );
    }

    #[test]
    fn mid_turn_pre_invocation_is_dropped() {
        let base = json!({"conversationId": "c", "hookEventName": "PreInvocation", "invocationNum": 1});
        assert!(event_from(&base, "antigravity", 1).is_none());
        let first = json!({"conversationId": "c", "hookEventName": "PreInvocation", "invocationNum": 0});
        assert_eq!(event_from(&first, "codex", 1).unwrap()["event"], "UserPromptSubmit");
        assert_eq!(event_from(&first, "codex", 1).unwrap()["host"], "antigravity");
    }

    fn proc(pid: i64, name: &str) -> crate::subs::Proc {
        crate::subs::Proc { pid, parent: 0, started: String::new(), name: name.into() }
    }

    #[test]
    fn the_agent_is_the_first_ancestor_that_is_not_a_shell() {
        assert_eq!(agent_pid(&[proc(9, "bash"), proc(8, "zsh"), proc(7, "codex"), proc(1, "rex")]), Some(7));
        assert_eq!(agent_pid(&[proc(9, "sh")]), None);
    }

    fn rex_env(name: &str) -> Option<String> {
        match name {
            "REX_BLOCK" => Some("block:abc".to_string()),
            "REX_SERVER" => Some("/s.sock".to_string()),
            _ => None,
        }
    }

    fn in_rex() -> Vec<crate::subs::Proc> {
        vec![proc(9, "zsh"), proc(8, "codex"), proc(7, "zsh"), proc(6, "login"), proc(5, "rex")]
    }

    #[test]
    fn a_rex_tab_reports_its_block_server_and_agent_pid() {
        let (terminal, pid) = terminal_of(&rex_env, &in_rex(), || Some(42)).unwrap();
        assert_eq!(terminal, json!({"kind": "rex", "block": "block:abc", "server": "/s.sock"}));
        assert_eq!(pid, 42);
    }

    #[test]
    fn outside_rex_or_without_a_pid_nothing_is_reported() {
        assert!(terminal_of(&|_| None, &in_rex(), || Some(1)).is_none());
        assert!(terminal_of(&|_| Some(String::new()), &in_rex(), || Some(1)).is_none());
        assert!(terminal_of(&|n| (n == "REX_BLOCK").then(|| "b".into()), &in_rex(), || None).is_none());
    }

    #[test]
    fn a_rex_block_inherited_by_a_process_outside_rex_is_not_reported() {
        let detached = [proc(9, "zsh"), proc(8, "codex")];
        assert!(terminal_of(&rex_env, &detached, || Some(8)).is_none());
    }

    #[test]
    fn an_omp_edit_names_the_files_it_opens() {
        let input = json!({"session_id": "s", "hook_event_name": "PreToolUse", "tool_name": "edit", "cwd": "/p", "tool_input": {"input": "@@:open pages/a.html\n@@:find\nRetries: 9\n@@:rep\nRetries: 10\n@@:open /q/b.html\n@@:after\nx\n"}});
        assert_eq!(event_from(&input, "omp", 1).unwrap()["paths"], json!(["/p/pages/a.html", "/q/b.html"]));
    }

    #[test]
    fn a_finished_tool_names_the_files_it_wrote() {
        let input = json!({"session_id": "s", "hook_event_name": "PostToolUse", "tool_name": "Edit", "cwd": "/p", "tool_input": {"file_path": "a.html"}});
        let event = event_from(&input, "claude", 1).unwrap();
        assert_eq!(event["paths"], json!(["/p/a.html"]));
        assert_eq!(event["tool"], "Edit");
    }

    #[test]
    fn long_tool_names_are_left_out() {
        let input = json!({"session_id": "s", "hook_event_name": "PreToolUse", "tool_name": "x".repeat(65)});
        let event = event_from(&input, "claude", 1).unwrap();
        assert!(event.get("tool").is_none());
        assert_eq!(event["paths"], json!([]));
    }
}
