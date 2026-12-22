mod json;
use json::*;

use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, Instant, SystemTime};

const USAGE: &str = "usage:
  claude-hook run <Event> <guard|open> <program> [args...]
  claude-hook cached-text <file> --max-age <seconds> --stale <line> --absent <line>
  claude-hook render --raw <settings.json> --dir <runtime dir> --runner <claude-hook> --out <dir> [--guard-event <Event>]... [--probe]";

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Kind {
    Guard,
    Open,
}

impl Kind {
    fn parse(s: &str) -> Option<Kind> {
        match s {
            "guard" => Some(Kind::Guard),
            "open" => Some(Kind::Open),
            _ => None,
        }
    }

    fn name(self) -> &'static str {
        match self {
            Kind::Guard => "guard",
            Kind::Open => "open",
        }
    }
}

#[derive(Debug)]
enum Ran {
    NotStarted(String),
    Exited {
        code: i32,
        stdout: Vec<u8>,
        stderr: Vec<u8>,
    },
    Signalled {
        signal: i32,
    },
}

#[derive(Debug, PartialEq, Eq)]
struct Reply {
    code: i32,
    stdout: Vec<u8>,
    stderr: Vec<u8>,
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let code = match args.first().map(String::as_str) {
        Some("run") => cmd_run(&args[1..]),
        Some("cached-text") => cmd_cached_text(&args[1..]),
        Some("render") => cmd_render(&args[1..]),
        Some("--help") | Some("-h") => {
            println!("{USAGE}");
            0
        }
        Some(other) => {
            eprintln!("error: unrecognized subcommand '{other}'\n\n{USAGE}");
            2
        }
        None => {
            eprintln!("{USAGE}");
            2
        }
    };
    std::process::exit(code);
}

fn wants_help(args: &[String]) -> bool {
    args.iter().any(|a| a == "--help" || a == "-h")
}

fn cmd_run(args: &[String]) -> i32 {
    if wants_help(&args[..args.len().min(2)]) {
        println!("{USAGE}");
        return 0;
    }
    let mut input = Vec::new();
    let _ = std::io::stdin().read_to_end(&mut input);
    let reply = match (args.first(), args.get(1).and_then(|k| Kind::parse(k)), args.get(2)) {
        (Some(event), Some(kind), Some(_)) => {
            let argv = &args[2..];
            judge(event, kind, &argv[0], run(argv, &input))
        }
        _ => fail_open(
            args.first().map(String::as_str).unwrap_or("hook"),
            "claude-hook run",
            &format!("malformed registration {args:?}"),
        ),
    };
    let _ = std::io::stdout().write_all(&reply.stdout);
    let _ = std::io::stderr().write_all(&reply.stderr);
    reply.code
}

fn run(argv: &[String], input: &[u8]) -> Ran {
    let child = Command::new(&argv[0])
        .args(&argv[1..])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn();
    let mut child = match child {
        Ok(c) => c,
        Err(e) => return Ran::NotStarted(e.to_string()),
    };
    let feeder = child.stdin.take().map(|mut stdin| {
        let input = input.to_vec();
        std::thread::spawn(move || {
            let _ = stdin.write_all(&input);
        })
    });
    let output = match child.wait_with_output() {
        Ok(o) => o,
        Err(e) => return Ran::NotStarted(e.to_string()),
    };
    if let Some(f) = feeder {
        let _ = f.join();
    }
    match output.status.code() {
        Some(code) => Ran::Exited {
            code,
            stdout: output.stdout,
            stderr: output.stderr,
        },
        None => {
            use std::os::unix::process::ExitStatusExt;
            Ran::Signalled {
                signal: output.status.signal().unwrap_or(0),
            }
        }
    }
}

fn judge(event: &str, kind: Kind, program: &str, ran: Ran) -> Reply {
    match ran {
        Ran::NotStarted(e) => fail_open(event, program, &format!("did not start ({e})")),
        Ran::Signalled { signal } => fail_open(event, program, &format!("killed by signal {signal}")),
        Ran::Exited {
            code,
            stdout,
            stderr,
        } => {
            let denies = is_terminal(&stdout);
            match (kind, code) {
                (Kind::Open, 0) if denies => fail_open(
                    event,
                    program,
                    &format!("asked to block, and a {event} hook never blocks"),
                ),
                (_, 0) => Reply {
                    code: 0,
                    stdout,
                    stderr,
                },
                (Kind::Guard, _) if code == 2 || denies => Reply {
                    code,
                    stdout,
                    stderr,
                },
                _ => fail_open(
                    event,
                    program,
                    &format!("exited {code}{}", first_line(&stderr)),
                ),
            }
        }
    }
}

fn fail_open(event: &str, program: &str, cause: &str) -> Reply {
    Reply {
        code: 0,
        stdout: Vec::new(),
        stderr: format!("claude-hook {event}: {program}: failed open, {cause}\n").into_bytes(),
    }
}

fn first_line(stderr: &[u8]) -> String {
    let text = String::from_utf8_lossy(stderr);
    match text.lines().map(str::trim).find(|l| !l.is_empty()) {
        Some(l) => format!(": {l}"),
        None => String::new(),
    }
}

fn is_terminal(stdout: &[u8]) -> bool {
    let Some(JsonValue::Object(o)) = parse_json(&String::from_utf8_lossy(stdout)) else {
        return false;
    };
    let is = |v: Option<&JsonValue>, want: &JsonValue| v == Some(want);
    is(o.get("decision"), &JsonValue::Str("block".into()))
        || is(o.get("continue"), &JsonValue::Bool(false))
        || match o.get("hookSpecificOutput") {
            Some(JsonValue::Object(h)) => {
                is(h.get("permissionDecision"), &JsonValue::Str("deny".into()))
                    || matches!(h.get("decision"), Some(JsonValue::Object(d)) if is(d.get("behavior"), &JsonValue::Str("deny".into())))
            }
            _ => false,
        }
}

#[derive(Debug, Clone, PartialEq, Eq)]
enum Cached {
    Fresh(String),
    Stale { text: String, age: Duration },
    Absent,
}

fn read_cached(path: &Path, now: SystemTime, max_age: Duration) -> Cached {
    let Ok(modified) = fs::metadata(path).and_then(|m| m.modified()) else {
        return Cached::Absent;
    };
    let Ok(text) = fs::read_to_string(path) else {
        return Cached::Absent;
    };
    let age = now.duration_since(modified).unwrap_or_default();
    if age > max_age {
        Cached::Stale { text, age }
    } else {
        Cached::Fresh(text)
    }
}

fn age_text(age: Duration) -> String {
    let s = age.as_secs();
    if s < 120 {
        format!("{s}s")
    } else if s < 7200 {
        format!("{}m", s / 60)
    } else if s < 172_800 {
        format!("{}h", s / 3600)
    } else {
        format!("{}d", s / 86400)
    }
}

fn render_cached(cached: &Cached, stale: &str, absent: &str) -> String {
    match cached {
        Cached::Fresh(text) => text.clone(),
        Cached::Stale { text, age } => format!("{}\n{text}", stale.replace("{age}", &age_text(*age))),
        Cached::Absent => format!("{absent}\n"),
    }
}

fn flags(args: &[String]) -> Result<(Vec<String>, BTreeMap<String, Vec<String>>, BTreeSet<String>), String> {
    let mut positional = Vec::new();
    let mut valued: BTreeMap<String, Vec<String>> = BTreeMap::new();
    let mut switches = BTreeSet::new();
    let mut i = 0;
    while i < args.len() {
        let a = &args[i];
        if a == "--probe" {
            switches.insert(a.clone());
            i += 1;
        } else if let Some(name) = a.strip_prefix("--") {
            let v = args.get(i + 1).ok_or(format!("--{name} needs a value"))?;
            valued.entry(name.to_string()).or_default().push(v.clone());
            i += 2;
        } else {
            positional.push(a.clone());
            i += 1;
        }
    }
    Ok((positional, valued, switches))
}

fn one<'a>(valued: &'a BTreeMap<String, Vec<String>>, name: &str) -> Result<&'a str, String> {
    match valued.get(name).map(Vec::as_slice) {
        Some([v]) => Ok(v),
        _ => Err(format!("--{name} is required once")),
    }
}

fn cmd_cached_text(args: &[String]) -> i32 {
    if wants_help(args) {
        println!("{USAGE}");
        return 0;
    }
    let parsed = flags(args).and_then(|(pos, valued, _)| {
        let [file] = pos.as_slice() else {
            return Err("one file is required".to_string());
        };
        let max_age: u64 = one(&valued, "max-age")?
            .parse()
            .map_err(|_| "--max-age takes seconds".to_string())?;
        Ok((
            PathBuf::from(file),
            max_age,
            one(&valued, "stale")?.to_string(),
            one(&valued, "absent")?.to_string(),
        ))
    });
    match parsed {
        Ok((file, max_age, stale, absent)) => {
            let cached = read_cached(&file, SystemTime::now(), Duration::from_secs(max_age));
            let _ = std::io::stdout().write_all(render_cached(&cached, &stale, &absent).as_bytes());
            0
        }
        Err(e) => {
            eprintln!("error: {e}\n\n{USAGE}");
            2
        }
    }
}

fn split_words(command: &str) -> Result<Vec<String>, String> {
    let mut words = Vec::new();
    let mut word = String::new();
    let mut started = false;
    let mut chars = command.chars().peekable();
    while let Some(c) = chars.next() {
        match c {
            ' ' | '\t' => {
                if started {
                    words.push(std::mem::take(&mut word));
                    started = false;
                }
            }
            '\'' => {
                started = true;
                loop {
                    match chars.next() {
                        Some('\'') => break,
                        Some(c) => word.push(c),
                        None => return Err("unterminated single quote".into()),
                    }
                }
            }
            '"' => {
                started = true;
                loop {
                    match chars.next() {
                        Some('"') => break,
                        Some('\\') => match chars.next() {
                            Some(c @ ('"' | '\\' | '$' | '`')) => word.push(c),
                            Some(c) => {
                                word.push('\\');
                                word.push(c);
                            }
                            None => return Err("unterminated double quote".into()),
                        },
                        Some(c @ ('$' | '`')) => return Err(format!("shell expansion `{c}` inside double quotes")),
                        Some(c) => word.push(c),
                        None => return Err("unterminated double quote".into()),
                    }
                }
            }
            '\\' => {
                started = true;
                match chars.next() {
                    Some(c) => word.push(c),
                    None => return Err("trailing backslash".into()),
                }
            }
            c if "|&;<>()$`*?[]~#{}\n".contains(c) => {
                return Err(format!("shell syntax `{c}`: a hook command is one program and its arguments"))
            }
            c => {
                started = true;
                word.push(c);
            }
        }
    }
    if started {
        words.push(word);
    }
    if words.is_empty() {
        return Err("empty command".into());
    }
    Ok(words)
}

fn quote(word: &str) -> String {
    let safe = !word.is_empty()
        && word
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || "_./=:,+@%-".contains(c));
    if safe {
        word.to_string()
    } else {
        format!("'{}'", word.replace('\'', "'\\''"))
    }
}

fn join_words(words: &[String]) -> String {
    words.iter().map(|w| quote(w)).collect::<Vec<_>>().join(" ")
}

const STORE: &str = "/nix/store/";

fn store_name_len(rest: &str) -> Option<usize> {
    let bytes = rest.as_bytes();
    if bytes.len() < 34 || bytes[32] != b'-' {
        return None;
    }
    if !bytes[..32].iter().all(|b| b.is_ascii_digit() || b.is_ascii_lowercase()) {
        return None;
    }
    let tail = rest[33..]
        .find(|c: char| !(c.is_ascii_alphanumeric() || "+-._?=".contains(c)))
        .unwrap_or(rest.len() - 33);
    if tail == 0 {
        None
    } else {
        Some(33 + tail)
    }
}

fn rewrite_store(word: &str, dir: &str, names: &mut BTreeSet<String>) -> String {
    let mut out = String::new();
    let mut rest = word;
    while let Some(at) = rest.find(STORE) {
        out.push_str(&rest[..at]);
        let after = &rest[at + STORE.len()..];
        match store_name_len(after) {
            Some(n) => {
                names.insert(after[..n].to_string());
                out.push_str(dir);
                out.push_str("/store/");
                out.push_str(&after[..n]);
                rest = &after[n..];
            }
            None => {
                out.push_str(STORE);
                rest = after;
            }
        }
    }
    out.push_str(rest);
    out
}

fn is_executable(path: &Path) -> bool {
    use std::os::unix::fs::PermissionsExt;
    fs::metadata(path).is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0)
}

fn probe(words: &[String], home: &Path, limit: Duration) -> Result<(), String> {
    let program = Path::new(&words[0]);
    if !program.is_absolute() {
        return Err(format!("`{}` is not an absolute path", words[0]));
    }
    if !is_executable(program) {
        return Err(format!("`{}` is missing or not executable", words[0]));
    }
    let Some(sub) = words.get(1).filter(|w| !w.starts_with('-') && !w.contains('/')) else {
        return Ok(());
    };
    let _ = fs::create_dir_all(home);
    let mut child = Command::new(program)
        .arg(sub)
        .arg("--help")
        .env("HOME", home)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| format!("`{} {sub} --help` did not start ({e})", words[0]))?;
    let started = Instant::now();
    let status = loop {
        match child.try_wait() {
            Ok(Some(s)) => break s,
            Ok(None) if started.elapsed() > limit => {
                let _ = child.kill();
                let _ = child.wait();
                return Err(format!("`{} {sub} --help` did not answer in {}s", words[0], limit.as_secs()));
            }
            Ok(None) => std::thread::sleep(Duration::from_millis(20)),
            Err(e) => return Err(format!("`{} {sub} --help` was lost ({e})", words[0])),
        }
    };
    if status.success() {
        return Ok(());
    }
    let mut stderr = Vec::new();
    if let Some(mut e) = child.stderr.take() {
        let _ = e.read_to_end(&mut stderr);
    }
    Err(format!(
        "`{}` does not support the subcommand `{sub}` (`{sub} --help` exited {}{})",
        words[0],
        status.code().map_or("by signal".to_string(), |c| c.to_string()),
        first_line(&stderr)
    ))
}

struct Rendered {
    settings: JsonValue,
    store_names: BTreeSet<String>,
}

fn render_settings(
    raw: &JsonValue,
    dir: &str,
    guard_events: &BTreeSet<String>,
    probe_home: Option<&Path>,
) -> Result<Rendered, Vec<String>> {
    let mut store_names = BTreeSet::new();
    let mut failures = Vec::new();
    let JsonValue::Object(mut root) = raw.clone() else {
        return Err(vec!["settings are not a JSON object".into()]);
    };
    if let Some(JsonValue::Object(events)) = root.get_mut("hooks") {
        for (event, rules) in events.iter_mut() {
            let kind = if guard_events.contains(event) { Kind::Guard } else { Kind::Open };
            let JsonValue::Array(rules) = rules else { continue };
            for (i, rule) in rules.iter_mut().enumerate() {
                let JsonValue::Object(rule) = rule else { continue };
                let Some(JsonValue::Array(hooks)) = rule.get_mut("hooks") else { continue };
                for (j, hook) in hooks.iter_mut().enumerate() {
                    let JsonValue::Object(hook) = hook else { continue };
                    if hook.get("type") != Some(&JsonValue::Str("command".into())) {
                        continue;
                    }
                    let Some(JsonValue::Str(command)) = hook.get("command").cloned() else { continue };
                    let at = format!("hooks.{event}[{i}].hooks[{j}] `{command}`");
                    let words = match split_words(&command) {
                        Ok(w) => w,
                        Err(e) => {
                            failures.push(format!("{at}: {e}"));
                            continue;
                        }
                    };
                    if let Some(home) = probe_home {
                        if let Err(e) = probe(&words, home, Duration::from_secs(20)) {
                            failures.push(format!("{at}: {e}"));
                            continue;
                        }
                    }
                    let mut wrapped = vec![
                        format!("{dir}/bin/claude-hook"),
                        "run".to_string(),
                        event.clone(),
                        kind.name().to_string(),
                    ];
                    wrapped.extend(words.iter().map(|w| rewrite_store(w, dir, &mut store_names)));
                    hook.insert("command".into(), JsonValue::Str(join_words(&wrapped)));
                }
            }
        }
    }
    if failures.is_empty() {
        Ok(Rendered {
            settings: JsonValue::Object(root),
            store_names,
        })
    } else {
        Err(failures)
    }
}

fn cmd_render(args: &[String]) -> i32 {
    if wants_help(args) {
        println!("{USAGE}");
        return 0;
    }
    match render_from(args) {
        Ok(()) => 0,
        Err(failures) => {
            for f in &failures {
                eprintln!("claude-hook render: {f}");
            }
            eprintln!("claude-hook render: {} hook(s) refused; nothing rendered", failures.len());
            1
        }
    }
}

fn render_from(args: &[String]) -> Result<(), Vec<String>> {
    let (_, valued, switches) = flags(args).map_err(|e| vec![e])?;
    let get = |n: &str| one(&valued, n).map(str::to_string).map_err(|e| vec![e]);
    let (raw_path, dir, runner, out) = (get("raw")?, get("dir")?, get("runner")?, PathBuf::from(get("out")?));
    let guard_events: BTreeSet<String> = valued.get("guard-event").cloned().unwrap_or_default().into_iter().collect();
    let text = fs::read_to_string(&raw_path).map_err(|e| vec![format!("reading {raw_path}: {e}")])?;
    let raw = parse_json(&text).ok_or_else(|| vec![format!("{raw_path} is not JSON")])?;
    let home = std::env::temp_dir().join("claude-hook-probe-home");
    let probe_home = switches.contains("--probe").then_some(home.as_path());
    let rendered = render_settings(&raw, &dir, &guard_events, probe_home)?;
    let io = |e: std::io::Error| vec![format!("writing {}: {e}", out.display())];
    fs::create_dir_all(out.join("runtime/bin")).map_err(io)?;
    fs::create_dir_all(out.join("runtime/store")).map_err(io)?;
    std::os::unix::fs::symlink(&runner, out.join("runtime/bin/claude-hook")).map_err(io)?;
    for name in &rendered.store_names {
        std::os::unix::fs::symlink(format!("{STORE}{name}"), out.join("runtime/store").join(name)).map_err(io)?;
    }
    fs::write(out.join("settings.json"), format_json(&rendered.settings)).map_err(io)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    fn scratch(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("claude-hook-test-{}-{name}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    fn script(dir: &Path, name: &str, body: &str) -> String {
        let path = dir.join(name);
        fs::write(&path, format!("#!/bin/sh\n{body}\n")).unwrap();
        fs::set_permissions(&path, fs::Permissions::from_mode(0o755)).unwrap();
        path.to_string_lossy().into_owned()
    }

    fn hook(event: &str, kind: Kind, argv: &[String]) -> Reply {
        judge(event, kind, &argv[0], run(argv, b"{\"hook_event_name\":\"x\"}"))
    }

    fn stderr(r: &Reply) -> String {
        String::from_utf8_lossy(&r.stderr).into_owned()
    }

    #[test]
    fn a_missing_program_fails_open_on_every_kind() {
        for (event, kind) in [("PreToolUse", Kind::Guard), ("UserPromptSubmit", Kind::Open)] {
            let r = hook(event, kind, &["/nix/store/gone-rust_guardrail-0.1.31/bin/guardrail".into(), "check".into()]);
            assert_eq!(r.code, 0);
            assert!(r.stdout.is_empty());
            assert_eq!(stderr(&r).lines().count(), 1);
            assert!(stderr(&r).contains(&format!("claude-hook {event}: /nix/store/gone-rust_guardrail-0.1.31/bin/guardrail: failed open, did not start")));
        }
    }

    #[test]
    fn a_usage_error_on_user_prompt_submit_fails_open() {
        let d = scratch("usage");
        let p = script(&d, "guardrail", "echo \"error: unrecognized subcommand 'cached-text'\" >&2\necho 'Usage: guardrail <COMMAND>' >&2\nexit 2");
        let r = hook("UserPromptSubmit", Kind::Open, &[p, "cached-text".into()]);
        assert_eq!(r.code, 0);
        assert!(r.stdout.is_empty());
        assert!(stderr(&r).ends_with("failed open, exited 2: error: unrecognized subcommand 'cached-text'\n"));
    }

    #[test]
    fn a_missing_program_inside_a_wrapper_fails_open() {
        let d = scratch("127");
        let p = script(&d, "wrapper", "/nix/store/gone/bin/x");
        let r = hook("SessionStart", Kind::Open, &[p]);
        assert_eq!(r.code, 0);
        assert!(stderr(&r).contains("failed open, exited 127"));
    }

    #[test]
    fn a_crash_fails_open_on_a_guard() {
        let d = scratch("crash");
        let p = script(&d, "crash", "kill -9 $$");
        let r = hook("PreToolUse", Kind::Guard, &[p]);
        assert_eq!(r.code, 0);
        assert!(stderr(&r).contains("failed open, killed by signal 9"));
    }

    #[test]
    fn a_guard_exit_without_a_decision_fails_open() {
        let d = scratch("exit1");
        let p = script(&d, "panic", "echo 'thread main panicked' >&2\nexit 101");
        let r = hook("PreToolUse", Kind::Guard, &[p]);
        assert_eq!(r.code, 0);
        assert!(stderr(&r).contains("failed open, exited 101: thread main panicked"));
    }

    #[test]
    fn a_deliberate_deny_still_blocks_a_guard_hook() {
        let d = scratch("deny");
        let json = script(&d, "json", "cat >/dev/null\necho '{\"decision\":\"block\",\"reason\":\"guardrail [x]: no\"}'\nexit 1");
        let r = hook("PreToolUse", Kind::Guard, &[json]);
        assert_eq!(r.code, 1);
        assert_eq!(String::from_utf8_lossy(&r.stdout), "{\"decision\":\"block\",\"reason\":\"guardrail [x]: no\"}\n");
        let two = script(&d, "two", "echo 'blocked: reason' >&2\nexit 2");
        let r = hook("PreToolUse", Kind::Guard, &[two]);
        assert_eq!(r.code, 2);
        assert_eq!(stderr(&r), "blocked: reason\n");
        let pd = script(&d, "pd", "echo '{\"hookSpecificOutput\":{\"permissionDecision\":\"deny\"}}'");
        let r = hook("PreToolUse", Kind::Guard, &[pd]);
        assert_eq!((r.code, r.stdout.is_empty()), (0, false));
    }

    #[test]
    fn a_context_hook_never_blocks() {
        let d = scratch("ctx");
        let two = script(&d, "two", "echo 'deny' >&2\nexit 2");
        assert_eq!(hook("UserPromptSubmit", Kind::Open, &[two]).code, 0);
        let json = script(&d, "json", "echo '{\"decision\":\"block\",\"reason\":\"r\"}'");
        let r = hook("SessionStart", Kind::Open, &[json]);
        assert_eq!(r.code, 0);
        assert!(r.stdout.is_empty());
        assert!(stderr(&r).contains("a SessionStart hook never blocks"));
    }

    #[test]
    fn success_passes_stdout_and_stdin_through() {
        let d = scratch("ok");
        let p = script(&d, "echo", "cat");
        let r = hook("UserPromptSubmit", Kind::Open, &[p]);
        assert_eq!(r.code, 0);
        assert_eq!(String::from_utf8_lossy(&r.stdout), "{\"hook_event_name\":\"x\"}");
    }

    #[test]
    fn the_probe_refuses_a_program_without_the_subcommand() {
        let d = scratch("probe");
        let skewed = script(&d, "guardrail", "case \"$1\" in check) exit 0;; *) echo \"error: unrecognized subcommand '$1'\" >&2; exit 2;; esac");
        let home = d.join("home");
        let e = probe(&[skewed.clone(), "cached-text".into(), "/f".into()], &home, Duration::from_secs(5)).unwrap_err();
        assert!(e.contains("does not support the subcommand `cached-text`"), "{e}");
        assert!(e.contains("unrecognized subcommand 'cached-text'"), "{e}");
        assert!(probe(&[skewed.clone(), "check".into()], &home, Duration::from_secs(5)).is_ok());
        assert!(probe(&[skewed, "--flag".into()], &home, Duration::from_secs(5)).is_ok());
        let e = probe(&["/nix/store/gone/bin/x".into(), "hook".into()], &home, Duration::from_secs(5)).unwrap_err();
        assert!(e.contains("missing or not executable"), "{e}");
    }

    #[test]
    fn the_probe_bounds_a_program_that_hangs() {
        let d = scratch("hang");
        let p = script(&d, "hang", "exec sleep 30");
        let e = probe(&[p, "hook".into()], &d, Duration::from_millis(300)).unwrap_err();
        assert!(e.contains("did not answer"), "{e}");
    }

    #[test]
    fn render_wraps_every_command_and_routes_store_paths_through_the_runtime() {
        let d = scratch("render");
        let ok = script(&d, "tool", "exit 0");
        let raw = parse_json(&format!(
            r#"{{"model":"x","hooks":{{
                "PreToolUse":[{{"matcher":"Bash","hooks":[{{"type":"command","command":"{ok} check"}}]}}],
                "UserPromptSubmit":[{{"hooks":[{{"type":"command","command":"/nix/store/0123456789abcdfghijklmnpqrsvwxyz-rust_tool-1.0/bin/tool cached-text /s/hook.txt --stale 'blind {{age}}'","timeout":5}},{{"type":"prompt","prompt":"p"}}]}}]
            }}}}"#
        ))
        .unwrap();
        let guards: BTreeSet<String> = ["PreToolUse".to_string()].into();
        let r = render_settings(&raw, "/h/.claude/hook-runtime", &guards, None).unwrap();
        let text = format_json(&r.settings);
        assert!(text.contains(&format!("\"/h/.claude/hook-runtime/bin/claude-hook run PreToolUse guard {ok} check\"")), "{text}");
        assert!(text.contains("\"/h/.claude/hook-runtime/bin/claude-hook run UserPromptSubmit open /h/.claude/hook-runtime/store/0123456789abcdfghijklmnpqrsvwxyz-rust_tool-1.0/bin/tool cached-text /s/hook.txt --stale 'blind {age}'\""), "{text}");
        assert!(!text.contains("/nix/store/"));
        assert!(text.contains("\"prompt\": \"p\""));
        assert!(text.contains("\"timeout\": 5"));
        assert_eq!(r.store_names, ["0123456789abcdfghijklmnpqrsvwxyz-rust_tool-1.0".to_string()].into());
    }

    #[test]
    fn render_refuses_the_skewed_build() {
        let d = scratch("skew");
        let skewed = script(&d, "guardrail", "case \"$1\" in check) exit 0;; *) exit 2;; esac");
        let raw = parse_json(&format!(
            r#"{{"hooks":{{"UserPromptSubmit":[{{"hooks":[{{"type":"command","command":"{skewed} cached-text /f --max-age 300"}}]}}],"PreToolUse":[{{"hooks":[{{"type":"command","command":"{skewed} check"}}]}}]}}}}"#
        ))
        .unwrap();
        let failures = render_settings(&raw, "/h", &BTreeSet::new(), Some(&d.join("home"))).err().unwrap();
        assert_eq!(failures.len(), 1, "{failures:?}");
        assert!(failures[0].starts_with("hooks.UserPromptSubmit[0].hooks[0]"), "{failures:?}");
        assert!(render_settings(&raw, "/h", &BTreeSet::new(), None).is_ok());
    }

    #[test]
    fn render_refuses_shell_it_cannot_route() {
        let raw = parse_json(r#"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"a | b"}]}]}}"#).unwrap();
        let failures = render_settings(&raw, "/h", &BTreeSet::new(), None).err().unwrap();
        assert!(failures[0].contains("shell syntax `|`"), "{failures:?}");
    }

    #[test]
    fn words_round_trip_through_quoting() {
        let words: Vec<String> = ["/bin/x", "cached-text", "it's {age}", "", "a\"b", "--max-age", "300"]
            .iter()
            .map(|s| s.to_string())
            .collect();
        assert_eq!(split_words(&join_words(&words)).unwrap(), words);
        assert_eq!(split_words(r#"a "b \"c\"" 'd e'"#).unwrap(), vec!["a", "b \"c\"", "d e"]);
        assert!(split_words("a $(b)").is_err());
        assert!(split_words(r#"a "$HOME""#).is_err());
    }

    #[test]
    fn store_rewrite_leaves_non_store_paths() {
        let mut names = BTreeSet::new();
        assert_eq!(rewrite_store("/nix/store/short", "/d", &mut names), "/nix/store/short");
        assert_eq!(rewrite_store("--config=/nix/store/0123456789abcdfghijklmnpqrsvwxyz-c.json", "/d", &mut names), "--config=/d/store/0123456789abcdfghijklmnpqrsvwxyz-c.json");
        assert_eq!(names.len(), 1);
    }

    fn written(dir: &Path, text: &str, at: SystemTime) -> PathBuf {
        let path = dir.join("hook.txt");
        fs::write(&path, text).unwrap();
        fs::File::options().write(true).open(&path).unwrap().set_modified(at).unwrap();
        path
    }

    #[test]
    fn cached_text_fresh_stale_absent() {
        let d = scratch("cached");
        let now = SystemTime::now();
        let max = Duration::from_secs(300);
        let fresh = written(&d, "a\nb\n", now - Duration::from_secs(300));
        assert_eq!(render_cached(&read_cached(&fresh, now, max), "s {age}", "absent"), "a\nb\n");
        let stale = written(&d, "a\n", now - Duration::from_secs(301));
        assert_eq!(render_cached(&read_cached(&stale, now, max), "blind {age}", "absent"), "blind 5m\na\n");
        let old = written(&d, "", now - Duration::from_secs(3 * 86400));
        assert_eq!(render_cached(&read_cached(&old, now, max), "blind {age}", "absent"), "blind 3d\n");
        assert_eq!(render_cached(&read_cached(&d.join("missing"), now, max), "s", "absent"), "absent\n");
        let future = written(&d, "f\n", now + Duration::from_secs(60));
        assert_eq!(render_cached(&read_cached(&future, now, max), "s", "a"), "f\n");
        assert_eq!(age_text(Duration::from_secs(119)), "119s");
        assert_eq!(age_text(Duration::from_secs(7199)), "119m");
        assert_eq!(age_text(Duration::from_secs(172_799)), "47h");
    }

    #[test]
    fn cached_text_answers_help_and_refuses_bad_flags() {
        assert_eq!(cmd_cached_text(&["--help".into()]), 0);
        assert_eq!(cmd_cached_text(&["/f".into(), "--max-age".into(), "x".into()]), 2);
    }
}
