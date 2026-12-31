//! unbox: run the one real binary of an OCI image as a native, confined process.
//! No namespaces, no overlayfs, no runtime daemon. Prototype, x86-64 only, run as root.
//!
//! unbox plan <image>                     resolve the entrypoint, print the unit
//! unbox run  <image> <stage> [options]   confine and exec
//!   --binary P   name the binary when the entrypoint is a script
//!   --ro P / --rw P   file handles      --bind PORT   may listen here
//!   --snapshot P  frozen copy of a host file (e.g. /proc/meminfo)
//!   --env K=V    override              --syscalls F  allowlist, one name per line
use landlock::*;
use seccompiler::{apply_filter, BpfProgram, SeccompAction, SeccompCmpArgLen, SeccompCmpOp, SeccompCondition, SeccompFilter, SeccompRule};
use std::{collections::{BTreeMap, BTreeSet}, convert::TryInto, ffi::CString, fs, path::{Component, Path, PathBuf}, process::exit};

type R<T> = Result<T, Box<dyn std::error::Error>>;

fn main() {
    if let Err(e) = real() { eprintln!("unbox: refused: {e}"); exit(2) }
}

/// Resolve `p` inside `root`, treating every symlink as relative to the image, never the host.
fn resolve(root: &Path, p: &str) -> R<PathBuf> {
    let mut todo: Vec<String> = parts(p); let mut cur = PathBuf::from("/"); let mut hops = 0;
    while let Some(c) = todo.pop() {
        if c == ".." { cur.pop(); continue }
        let next = cur.join(&c); let host = root.join(next.strip_prefix("/")?);
        match fs::symlink_metadata(&host) {
            Ok(m) if m.file_type().is_symlink() => {
                hops += 1; if hops > 40 { return Err("symlink loop".into()) }
                let t = fs::read_link(&host)?; let t = t.to_str().ok_or("bad link")?.to_owned();
                if t.starts_with('/') { cur = "/".into() }
                todo.extend(parts(&t));
            }
            Ok(_) => cur = next,
            Err(_) => return Err(format!("{} is not in the image", next.display()).into()),
        }
    }
    Ok(cur)
}
fn parts(p: &str) -> Vec<String> {
    Path::new(p).components().rev().filter_map(|c| match c {
        Component::Normal(s) => s.to_str().map(String::from), Component::ParentDir => Some("..".into()), _ => None }).collect()
}
fn host(root: &Path, p: &Path) -> PathBuf { root.join(p.strip_prefix("/").unwrap()) }

fn which(root: &Path, n: &str, path: &str) -> R<PathBuf> {
    if n.contains('/') { return resolve(root, n) }
    path.split(':').find_map(|d| resolve(root, &format!("{d}/{n}")).ok()).ok_or_else(|| format!("{n} is not on PATH").into())
}

/// Peel init shims and trivial `sh -c word` wrappers. Anything smarter is a human decision.
fn unwrap(mut a: Vec<String>) -> R<Vec<String>> {
    loop {
        let base = a.first().ok_or("no entrypoint")?.rsplit('/').next().unwrap().to_owned();
        match base.as_str() {
            "tini" | "dumb-init" => { a.remove(0); if a.first().map(|s| s == "--").unwrap_or(false) { a.remove(0); }
                if a.first().map(|s| s.starts_with('-')).unwrap_or(true) { return Err(format!("{base} has options").into()) } }
            "sh" | "bash" | "ash" => {
                if a.len() == 3 && a[1] == "-c" && a[2].chars().all(|c| c.is_ascii_alphanumeric() || "/._- ".contains(c)) {
                    a = a[2].split_whitespace().map(String::from).collect();
                } else { return Err("the entrypoint is a shell; name the binary with --binary".into()) } }
            _ => return Ok(a),
        }
    }
}

/// Binary, loader and shared libraries. Needs of dlopen are invisible here.
fn closure(root: &Path, bin: &Path) -> R<BTreeMap<PathBuf, PathBuf>> {
    const DIRS: [&str; 6] = ["/lib", "/usr/lib", "/lib64", "/usr/local/lib", "/lib/x86_64-linux-gnu", "/usr/lib/x86_64-linux-gnu"];
    let mut out = BTreeMap::new(); let mut todo = vec![(bin.to_path_buf(), bin.to_path_buf())];
    while let Some((want, real)) = todo.pop() {
        if out.contains_key(&want) { continue }
        let b = fs::read(host(root, &real))?;
        if b.starts_with(b"#!") { return Err(format!("{} is a script; name the binary with --binary", real.display()).into()) }
        let e = goblin::elf::Elf::parse(&b).map_err(|_| format!("{} is not ELF", real.display()))?;
        if let Some(i) = e.interpreter { todo.push((i.into(), resolve(root, i)?)) }
        for l in &e.libraries {
            let (w, r) = DIRS.iter().find_map(|d| { let w = format!("{d}/{l}"); resolve(root, &w).ok().map(|r| (w, r)) })
                .ok_or_else(|| format!("library {l} not found"))?;
            todo.push((w.into(), r));
        }
        out.insert(want, real);
    }
    Ok(out)
}

fn real() -> R<()> {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let (mode, img) = (a.first().ok_or("usage: unbox plan|run <image> ...")?.as_str(), PathBuf::from(a.get(1).ok_or("no image")?));
    let root = img.join("root");
    let cfg: serde_json::Value = serde_json::from_slice(&fs::read(img.join("config.json"))?)?;
    let c = &cfg["config"];
    let list = |k: &str| -> Vec<String> { c[k].as_array().map(|v| v.iter().filter_map(|x| x.as_str().map(String::from)).collect()).unwrap_or_default() };
    let mut env: BTreeMap<String, String> = list("Env").iter().filter_map(|e| e.split_once('=').map(|(k, v)| (k.into(), v.into()))).collect();
    let (mut ro, mut rw, mut snap, mut bind, mut over, mut sys) = (vec![], vec![], vec![], vec![], None, None);
    let mut it = a.iter().skip(if mode == "run" { 3 } else { 2 });
    while let Some(k) = it.next() {
        let v = it.next().ok_or("option needs a value")?.clone();
        match k.as_str() { "--ro" => ro.push(v), "--rw" => rw.push(v), "--snapshot" => snap.push(v), "--bind" => bind.push(v.parse::<u16>()?), "--binary" => over = Some(v),
            "--syscalls" => sys = Some(v), "--env" => { let (k, v) = v.split_once('=').ok_or("K=V")?; env.insert(k.into(), v.into()); } _ => return Err(format!("unknown {k}").into()) }
    }
    let path = env.get("PATH").cloned().unwrap_or("/usr/bin:/bin".into());
    let mut argv = match over { Some(b) => vec![b], None => { let mut v = list("Entrypoint"); v.extend(list("Cmd")); unwrap(v)? } };
    let bin = which(&root, &argv[0], &path)?; argv[0] = bin.to_str().ok_or("path")?.into();
    let files = closure(&root, &bin)?;
    if mode == "plan" {
        println!("binary = {:?}\nargs   = {:?}\nfiles  = {:?}\nports  = {:?}\nvolumes = {:?}\nworkdir = {}", bin, &argv[1..], files.keys().collect::<Vec<_>>(),
            c["ExposedPorts"].as_object().map(|o| o.keys().collect::<Vec<_>>()).unwrap_or_default(), c["Volumes"].as_object().map(|o| o.keys().collect::<Vec<_>>()).unwrap_or_default(), c["WorkingDir"]);
        return Ok(());
    }
    if mode != "run" { return Err("usage: unbox plan|run".into()) }

    // Stage only what the unit declares. The rest of the image never reaches the node's view.
    let stage = PathBuf::from(a.get(2).ok_or("no stage directory")?);
    fs::create_dir(&stage).map_err(|e| format!("stage {}: {e}", stage.display()))?;
    for (want, real) in &files { copy(&host(&root, real), &host(&stage, want))?; }
    for p in &ro { let r = resolve(&root, p)?; copy(&host(&root, &r), &host(&stage, Path::new(p)))?; }
    for p in &rw { let d = host(&stage, Path::new(p)); fs::create_dir_all(&d)?; std::os::unix::fs::chown(&d, Some(65534), Some(65534))?; }
    // A frozen copy of a host file such as /proc/meminfo, instead of mounting /proc.
    for p in &snap { let d = host(&stage, Path::new(p)); fs::create_dir_all(d.parent().ok_or("path")?)?; fs::write(d, fs::read(p)?)?; ro.push(p.clone()); }
    let cwd = c["WorkingDir"].as_str().filter(|s| !s.is_empty()).unwrap_or("/");
    fs::create_dir_all(host(&stage, Path::new(cwd)))?;

    // The filter is built before chroot, installed last.
    let filter = match sys { Some(f) => Some(seccomp(&fs::read_to_string(f)?)?), None => { eprintln!("unbox: NO syscall filter (observe mode)"); None } };
    unsafe {
        let s = CString::new(stage.to_str().ok_or("stage")?)?; let w = CString::new(cwd)?; let slash = CString::new("/")?;
        // chroot only fixes what absolute paths mean. Landlock and seccomp are the confinement.
        ok(libc::chroot(s.as_ptr()))?; ok(libc::chdir(slash.as_ptr()))?; ok(libc::chdir(w.as_ptr()))?;
        ok(libc::syscall(libc::SYS_close_range, 3, u32::MAX, 0) as i32)?;
        ok(libc::setgroups(0, std::ptr::null()))?; ok(libc::setresgid(65534, 65534, 65534))?; ok(libc::setresuid(65534, 65534, 65534))?;
    }
    let abi = ABI::V4; let all = AccessFs::from_all(abi);
    let mut rs = Ruleset::default().set_compatibility(CompatLevel::HardRequirement).handle_access(all)?.handle_access(AccessNet::from_all(abi))?.create()?;
    for f in files.keys() { rs = rs.add_rule(PathBeneath::new(PathFd::new(f)?, AccessFs::Execute | AccessFs::ReadFile))?; }
    for p in &ro { let m = fs::metadata(p)?; rs = rs.add_rule(PathBeneath::new(PathFd::new(p)?, if m.is_dir() { AccessFs::ReadFile | AccessFs::ReadDir } else { AccessFs::ReadFile.into() }))?; }
    for p in &rw { rs = rs.add_rule(PathBeneath::new(PathFd::new(p)?, all & !AccessFs::Execute & !AccessFs::MakeSym & !AccessFs::MakeChar & !AccessFs::MakeBlock))?; }
    for p in &bind { rs = rs.add_rule(NetPort::new(*p, AccessNet::BindTcp))?; }
    if rs.restrict_self()?.ruleset != RulesetStatus::FullyEnforced { return Err("Landlock is not fully enforced".into()) }

    let av: Vec<CString> = argv.iter().map(|s| CString::new(s.as_str())).collect::<Result<_, _>>()?;
    let ev: Vec<CString> = env.iter().map(|(k, v)| CString::new(format!("{k}={v}"))).collect::<Result<_, _>>()?;
    let ptr = |v: &Vec<CString>| v.iter().map(|s| s.as_ptr()).chain([std::ptr::null()]).collect::<Vec<_>>();
    let (ap, ep) = (ptr(&av), ptr(&ev));
    if let Some(f) = filter { let n = no_clone3()?; apply_filter(&n)?; apply_filter(&f)?; }
    unsafe { libc::execve(av[0].as_ptr(), ap.as_ptr(), ep.as_ptr()); }
    Err(std::io::Error::last_os_error().into())
}
fn ok(r: i32) -> R<()> { if r != 0 { Err(std::io::Error::last_os_error().into()) } else { Ok(()) } }
fn copy(s: &Path, d: &Path) -> R<()> {
    let m = fs::symlink_metadata(s)?;
    if m.is_dir() { fs::create_dir_all(d)?; for e in fs::read_dir(s)? { let e = e?; copy(&e.path(), &d.join(e.file_name()))?; } }
    else if m.is_file() { fs::create_dir_all(d.parent().ok_or("path")?)?; fs::copy(s, d)?; }
    Ok(()) // links and devices are not carried over
}
fn seccomp(txt: &str) -> R<BpfProgram> {
    let names: BTreeSet<&str> = txt.lines().map(str::trim).filter(|l| !l.is_empty() && !l.starts_with('#')).collect();
    let nss = (libc::CLONE_NEWUSER | libc::CLONE_NEWNS | libc::CLONE_NEWNET | libc::CLONE_NEWPID | libc::CLONE_NEWIPC | libc::CLONE_NEWUTS | libc::CLONE_NEWCGROUP) as u64;
    let mut rules = BTreeMap::new();
    for n in names {
        let nr = *table().get(n).ok_or_else(|| format!("unknown syscall {n}"))?;
        let r = match n {
            // clone only for threads, never for namespaces
            "clone" => vec![SeccompRule::new(vec![SeccompCondition::new(0, SeccompCmpArgLen::Qword, SeccompCmpOp::MaskedEq(nss), 0)?])?],
            // sockets only for TCP over IPv4 and IPv6
            "socket" => [libc::AF_INET, libc::AF_INET6].iter().map(|f| Ok(SeccompRule::new(vec![SeccompCondition::new(0, SeccompCmpArgLen::Dword, SeccompCmpOp::Eq, *f as u64)?,
                SeccompCondition::new(1, SeccompCmpArgLen::Dword, SeccompCmpOp::MaskedEq(0xf), libc::SOCK_STREAM as u64)?])?)).collect::<R<_>>()?,
            _ => vec![],
        };
        rules.insert(nr, r);
    }
    // clone3 hides its flags behind a pointer, so it is answered ENOSYS (see no_clone3); libc then falls back to clone.
    rules.insert(libc::SYS_clone3, vec![]);
    Ok(SeccompFilter::new(rules, SeccompAction::KillProcess, SeccompAction::Allow, std::env::consts::ARCH.try_into()?)?.try_into()?)
}
fn no_clone3() -> R<BpfProgram> {
    let rules = BTreeMap::from([(libc::SYS_clone3, vec![])]);
    Ok(SeccompFilter::new(rules, SeccompAction::Allow, SeccompAction::Errno(libc::ENOSYS as u32), std::env::consts::ARCH.try_into()?)?.try_into()?)
}
fn table() -> BTreeMap<&'static str, i64> { include!(concat!(env!("CARGO_MANIFEST_DIR"), "/src/syscalls.in")).into_iter().collect() }
