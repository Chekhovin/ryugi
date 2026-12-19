use std::path::{Path, PathBuf};
use std::sync::Mutex;

use serde_json::Value;

use crate::text::ulen;
use crate::wake::{wake_message_within, NOTIFICATION_LIMIT, NOTIFICATION_TOTAL};

const HEAD: &str = "Changed by others since you last looked:";
const INLINE_ROOM: usize = 1200;
const KEEP_SPILLS: usize = 10;

pub type Fetch = Box<dyn Fn(&Path, &str, &str) -> String + Send + Sync>;

// The hub moves the session's read position when it answers, so a report taken here is never
// repeated at the next prompt; it stays held until a delivery carries it.
pub struct Unsent {
    project: PathBuf,
    fetch: Fetch,
    held: Mutex<String>,
}

impl Unsent {
    pub fn new(project: PathBuf) -> Unsent {
        Unsent::with(
            project,
            Box::new(|project, host, session| crate::context::others_text(project, host, session, crate::context::OTHERS_WAIT)),
        )
    }

    pub fn with(project: PathBuf, fetch: Fetch) -> Unsent {
        Unsent { project, fetch, held: Mutex::default() }
    }

    pub fn take(&self, event: &Value) -> String {
        let reader = &event["reader"];
        let asked = reader["host"].as_str().zip(reader["session"].as_str()).filter(|(h, s)| !h.is_empty() && !s.is_empty());
        let fresh = asked.map(|(host, session)| (self.fetch)(&self.project, asked_as(host), session)).unwrap_or_default();
        let mut held = self.held.lock().unwrap();
        *held = merge(&held, &fresh);
        held.clone()
    }

    pub fn sent(&self) {
        self.held.lock().unwrap().clear();
    }

    pub fn project(&self) -> &Path {
        &self.project
    }
}

fn asked_as(host: &str) -> &str {
    match host {
        "pi" if crate::subs::agent_of("pi") == "OMP" => "omp",
        other => other,
    }
}

fn merge(held: &str, fresh: &str) -> String {
    let fresh = fresh.trim_end();
    if fresh.is_empty() {
        return held.to_string();
    }
    if held.is_empty() {
        return fresh.to_string();
    }
    let body = fresh.strip_prefix(HEAD).map(|rest| rest.trim_start_matches('\n')).unwrap_or(fresh);
    format!("{held}\n{body}")
}

pub fn with_changes(wake: String, others: &str) -> String {
    match others.is_empty() {
        true => wake,
        false => format!("{wake}\n\n{others}"),
    }
}

pub fn monitor_text(event: &Value, others: &str, project: &Path) -> String {
    if others.is_empty() {
        return wake_message_within(event, Some(NOTIFICATION_LIMIT), NOTIFICATION_TOTAL);
    }
    let inline = ulen(others) <= INLINE_ROOM && others.lines().all(|line| ulen(line) <= NOTIFICATION_LIMIT);
    let part = match inline {
        true => others.to_string(),
        false => {
            let session = event["reader"]["session"].as_str().unwrap_or_default();
            pointer(others, spill(project, session, others).as_deref())
        }
    };
    let room = NOTIFICATION_TOTAL.saturating_sub(ulen(&part) + 2);
    with_changes(wake_message_within(event, Some(NOTIFICATION_LIMIT), room), &part)
}

fn artifacts_in(others: &str) -> Vec<&str> {
    let mut names: Vec<&str> = Vec::new();
    for line in others.lines() {
        if line.starts_with(' ') || line == HEAD || line.starts_with("Full diff:") || line.is_empty() {
            continue;
        }
        let name = line.split(" · ").next().unwrap_or(line);
        if !names.contains(&name) {
            names.push(name);
        }
    }
    names
}

fn pointer(others: &str, file: Option<&str>) -> String {
    let tail = match file {
        Some(file) => format!(" Full diff: {file} (read it before you write to them)."),
        None => " Read them again before you write to them.".to_string(),
    };
    let names = artifacts_in(others);
    let mut shown: Vec<&str> = Vec::new();
    for (i, name) in names.iter().enumerate() {
        let left = names.len() - i - 1;
        let more = if left > 0 { format!(" and {left} more") } else { String::new() };
        let next = [shown.as_slice(), &[name]].concat().join(", ");
        if ulen(&format!("{HEAD} {next}{more}.{tail}")) > NOTIFICATION_LIMIT {
            break;
        }
        shown.push(name);
    }
    let left = names.len() - shown.len();
    let more = if left > 0 { format!(" and {left} more") } else { String::new() };
    let line = format!("{HEAD} {}{more}.{tail}", shown.join(", "));
    match ulen(&line) <= NOTIFICATION_LIMIT {
        true => line,
        false => crate::text::uslice(&line, NOTIFICATION_LIMIT),
    }
}

fn spill(project: &Path, session: &str, others: &str) -> Option<String> {
    let dir = crate::paths::artifacts_root(project).join(".state/others").join(crate::context::sha16(session));
    std::fs::create_dir_all(&dir).ok()?;
    let file = dir.join(format!("{}.txt", crate::input::now_ms()));
    crate::subs::write_private(&file, &format!("{others}\n")).ok()?;
    prune(&dir);
    let shown = file.strip_prefix(project).unwrap_or(&file);
    Some(shown.to_string_lossy().into_owned())
}

fn prune(dir: &Path) {
    let Ok(entries) = std::fs::read_dir(dir) else { return };
    let mut files: Vec<PathBuf> = entries.flatten().map(|e| e.path()).filter(|p| p.extension().is_some_and(|x| x == "txt")).collect();
    files.sort();
    let extra = files.len().saturating_sub(KEEP_SPILLS);
    for old in &files[..extra] {
        let _ = std::fs::remove_file(old);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;
    use std::collections::VecDeque;
    use std::sync::Arc;

    fn answers(session: &str) -> Value {
        json!({"type": "ryugi-answers", "artifact": "document/a", "submit": "s1", "questions": 1, "command": "c", "reader": {"host": "claude", "session": session}})
    }

    fn scripted(replies: &[&str]) -> (Fetch, Arc<Mutex<Vec<(String, String)>>>) {
        let replies = Mutex::new(replies.iter().map(|r| r.to_string()).collect::<VecDeque<_>>());
        let asked = Arc::<Mutex<Vec<(String, String)>>>::default();
        let seen = asked.clone();
        let fetch: Fetch = Box::new(move |_, host, session| {
            seen.lock().unwrap().push((host.to_string(), session.to_string()));
            replies.lock().unwrap().pop_front().unwrap_or_default()
        });
        (fetch, asked)
    }

    fn report(artifact: &str, line: &str) -> String {
        format!("{HEAD}\n{artifact} · human in the viewer\n  {line}")
    }

    #[test]
    fn a_wake_asks_the_hub_as_its_reader_and_carries_the_report() {
        let (fetch, asked) = scripted(&[&report("artboard/home", "removed <p> in pages/a.html")]);
        let unsent = Unsent::with(PathBuf::from("/p"), fetch);
        let others = unsent.take(&answers("s-1"));
        assert_eq!(asked.lock().unwrap().as_slice(), [("claude".to_string(), "s-1".to_string())]);
        let text = with_changes(crate::wake::wake_message(&answers("s-1"), None), &others);
        assert!(text.starts_with("Ryugi answers document/a submitted"), "{text}");
        assert!(text.ends_with("artboard/home · human in the viewer\n  removed <p> in pages/a.html"), "{text}");
    }

    #[test]
    fn a_delivered_report_is_not_given_again() {
        let (fetch, _) = scripted(&[&report("artboard/home", "a"), ""]);
        let unsent = Unsent::with(PathBuf::from("/p"), fetch);
        assert!(!unsent.take(&answers("s")).is_empty());
        unsent.sent();
        assert_eq!(unsent.take(&answers("s")), "");
    }

    #[test]
    fn a_report_whose_delivery_failed_rides_on_the_next_attempt() {
        let (fetch, _) = scripted(&[&report("artboard/home", "first"), &report("document/plan", "second")]);
        let unsent = Unsent::with(PathBuf::from("/p"), fetch);
        unsent.take(&answers("s"));
        let both = unsent.take(&answers("s"));
        assert_eq!(both.matches(HEAD).count(), 1, "{both}");
        assert!(both.contains("  first") && both.contains("  second"), "{both}");
    }

    #[test]
    fn an_event_without_a_reader_does_not_ask_the_hub() {
        let (fetch, asked) = scripted(&[&report("artboard/home", "a")]);
        let unsent = Unsent::with(PathBuf::from("/p"), fetch);
        assert_eq!(unsent.take(&json!({"type": "ryugi-answers"})), "");
        assert!(asked.lock().unwrap().is_empty());
    }

    #[test]
    fn a_short_report_goes_into_the_monitor_line_as_it_is() {
        let t = crate::testdir::TestDir::new("others-inline");
        let others = report("artboard/home", "set color: red on <h1> in pages/a.html");
        let text = monitor_text(&answers("s"), &others, t.path());
        assert!(text.ends_with(&others), "{text}");
        assert!(!t.path().join(".artideck/artifacts/.state/others").exists());
    }

    #[test]
    fn a_long_report_is_saved_and_the_monitor_names_its_artifacts_and_file() {
        let t = crate::testdir::TestDir::new("others-spill");
        t.mkdir(".artideck");
        let long = "x".repeat(700);
        let others = format!("{}\n{}\n  {long}\nFull diff: .artideck/.state/agent-cursors/k/last.diff", report("artboard/home", "a"), "document/plan · Codex (session 1a2b3c4d)");
        let text = monitor_text(&answers("s"), &others, t.path());
        assert!(text.lines().all(|l| ulen(l) <= NOTIFICATION_LIMIT), "{text}");
        assert!(ulen(&text) <= NOTIFICATION_TOTAL);
        let last = text.lines().last().unwrap();
        assert!(last.starts_with(&format!("{HEAD} artboard/home, document/plan. Full diff: ")), "{last}");
        let file = last.split("Full diff: ").nth(1).unwrap().split(' ').next().unwrap();
        assert_eq!(std::fs::read_to_string(t.path().join(file)).unwrap(), format!("{others}\n"));
    }

    #[test]
    fn saved_reports_keep_only_the_latest_few() {
        let t = crate::testdir::TestDir::new("others-prune");
        let dir = t.mkdir("spills");
        for n in 0..KEEP_SPILLS + 3 {
            t.write(&format!("spills/{:013}.txt", n), "r");
        }
        prune(&dir);
        let mut left: Vec<String> = std::fs::read_dir(&dir).unwrap().flatten().map(|e| e.file_name().to_string_lossy().into_owned()).collect();
        left.sort();
        assert_eq!(left.len(), KEEP_SPILLS);
        assert_eq!(left[0], format!("{:013}.txt", 3));
    }
}
