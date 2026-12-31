//! Runs every scenario in `specs/features` that is tagged `@runs`. A step that
//! nobody wrote fails the run, and so does a run without scenarios.
//!
//! A `Given` prepares a machine and a signed plan, a `When` starts the machine, and
//! a `Then` looks at the machine. No step asks the code under test for its opinion.
#![allow(missing_docs)]
// Steps get owned strings, and some words in a step are only there for the reader.
#![allow(clippy::needless_pass_by_value, clippy::used_underscore_binding)]

use acceptance::{
    Draft, DraftBrick, DraftRange, Page, Running, TestBoard, Walker, name, public, walk,
};
use cucumber::gherkin::Step;
use cucumber::{World, WriterExt, given, then, when, writer};
use region::Stretch;
use wall::{Identity, Record, State, boot};

const KEY: [u8; 32] = [7; 32];
const OLD_KEY: [u8; 32] = [8; 32];
const MONITOR: [u8; 32] = [5; 32];
/// Any byte that is in no program.
const PATTERN: u8 = 0xEE;

#[derive(Debug, World)]
#[world(init = Self::new)]
struct Machine {
    board: TestBoard,
    draft: Draft,
    /// Plans that are on the disk, by their number.
    others: Vec<Draft>,
    walked: (Vec<Page>, usize),
}

/// What a brick has in memory, different for each brick and plan.
fn program(name: &str, number: u64) -> Vec<u8> {
    format!("program of {name} in plan {number}. ")
        .repeat(200)
        .into_bytes()
}

fn range(base: u64, len: u64, start: u64, program: Vec<u8>) -> DraftRange {
    DraftRange {
        base,
        len,
        start,
        program,
    }
}

/// A plan without bricks for the machine that [`Machine::new`] makes.
fn empty(number: u64) -> Draft {
    Draft {
        number,
        mode: plan::PARTITION,
        machine: "box-1".into(),
        monitor: MONITOR,
        control: 0,
        bricks: Vec::new(),
        key: KEY,
        second_key: None,
    }
}

/// A good plan with four bricks, not in the order of their cores or memory. Each
/// has two programs, one of them not at address 0, and empty memory.
fn good(number: u64) -> Draft {
    let mut draft = empty(number);
    for (name, first_core, cores, base) in [
        ("firewall", 5, 1, 0x3000_0000),
        ("control", 0, 1, 0x1000_0000),
        ("agent", 1, 2, 0x2000_0000),
        ("store", 3, 2, 0x0800_0000),
    ] {
        // Two plans on one disk have their programs in different places.
        let base = base + (number % 8) * 0x100_0000;
        draft.bricks.push(DraftBrick {
            name: name.into(),
            first_core,
            cores,
            ranges: vec![
                range(base, 0x40_0000, 0x100_0000, program(name, number)),
                range(base + 0x80_0000, 0x3000, 0, program("the loader", number)),
                range(base + 0x90_0000, 0x1000, 0x80_0000, Vec::new()),
            ],
        });
    }
    draft.control = 1;
    draft
}

impl Machine {
    fn new() -> Self {
        let mut board = TestBoard::new(Identity {
            machine: name("box-1"),
            monitor: MONITOR,
            key: public(&KEY),
        });
        let last = good(42).signed();
        board.record = Some(TestBoard::record_of(42, &last, public(&KEY)));
        Self {
            board,
            draft: empty(43),
            others: Vec::new(),
            walked: (Vec::new(), 0),
        }
    }

    fn agent(&mut self) -> &mut DraftBrick {
        let mut bricks = self.draft.bricks.iter_mut();
        bricks.find(|brick| brick.name == "agent").expect("agent")
    }

    /// Adds a brick with one core, the next one that is free.
    fn add(&mut self, name: &str, ranges: Vec<DraftRange>) {
        self.draft.bricks.push(DraftBrick {
            name: name.into(),
            first_core: self.draft.bricks.len() as u64,
            cores: 1,
            ranges,
        });
    }

    fn put_programs(&mut self, draft: &Draft) {
        for range in draft.bricks.iter().flat_map(|brick| &brick.ranges) {
            self.board.put(range.base, &range.program);
        }
    }

    /// Stores the plan in a place on the disk and its programs in memory.
    fn store(&mut self, place: usize, draft: &Draft) {
        self.board.places[place] = draft.signed();
        self.put_programs(draft);
    }

    /// Starts the machine. What it says is on the board.
    fn start(&mut self) {
        let mut state = Box::new(State::new());
        let answer = boot(&mut self.board, &mut state);
        assert_eq!(answer.is_ok(), !self.board.running.is_empty(), "{answer:?}");
    }

    fn running(&self, brick: &DraftBrick) -> &Running {
        let mut running = self.board.running.iter();
        let on = |r: &&Running| (r.first_core, r.cores) == (brick.first_core, brick.cores);
        running.find(on).expect("the brick runs on its cores")
    }

    /// This plan runs, and nothing else does.
    fn runs(&self, draft: &Draft) {
        assert_eq!(self.board.running.len(), draft.bricks.len());
        for brick in &draft.bricks {
            let running = self.running(brick);
            for walker in [Walker::Core, Walker::Device] {
                let (pages, _) = walk(|at| self.board.word(at), running.root, walker);
                exactly(&pages, &brick.ranges);
            }
        }
    }

    fn recorded(&self, draft: &Draft) {
        let record = TestBoard::record_of(draft.number, &draft.signed(), self.board.identity.key);
        assert_eq!(self.board.record, Some(record));
        assert_eq!(self.board.recorded, 1);
    }

    fn nothing_runs(&self) {
        assert!(self.board.running.is_empty(), "{:?}", self.board.running);
        assert_eq!(self.board.recorded, 0);
    }

    fn said(&self, reason: &str) {
        let said = &self.board.said;
        assert!(said.iter().any(|line| line == reason), "{said:?}");
    }
}

/// These pages are this memory, to read, write and run, and nothing else.
fn exactly(pages: &[Page], ranges: &[DraftRange]) {
    assert!(!ranges.is_empty(), "a brick with memory");
    for r in ranges {
        for offset in (0..r.len).step_by(4096) {
            let guest = r.start + offset;
            let hit = |p: &&Page| (p.guest..p.guest + p.size).contains(&guest);
            let hits: Vec<_> = pages.iter().filter(hit).collect();
            let [page] = hits[..] else {
                panic!("{guest:#x}: {hits:?}")
            };
            assert_eq!(page.place + (guest - page.guest), r.base + offset);
            assert!(page.read && page.write && page.run, "{page:?}");
        }
    }
    let mapped: u64 = pages.iter().map(|page| page.size).sum();
    assert_eq!(mapped, ranges.iter().map(|r| r.len).sum::<u64>());
}

fn number(text: &str) -> u64 {
    let digits = text.strip_prefix("0x").expect("numbers start with 0x");
    u64::from_str_radix(digits, 16).expect("a hexadecimal number")
}

// ---- Given: the machine

#[given(expr = "a machine with memory up to {word}")]
fn memory_up_to(machine: &mut Machine, limit: String) {
    let len = number(&limit);
    machine.board.usable = vec![Stretch { base: 0, len }];
}

#[given(expr = "a machine whose firmware calls {word} to {word} usable memory")]
fn usable(machine: &mut Machine, from: String, to: String) {
    machine.board.usable.clear();
    also_usable(machine, from, to);
}

#[given(expr = "its firmware also calls {word} to {word} usable memory")]
fn also_usable(machine: &mut Machine, from: String, to: String) {
    let base = number(&from);
    let len = number(&to) - base;
    machine.board.usable.push(Stretch { base, len });
}

#[given(
    expr = "a machine with {int} cores, and each number stands for a core with all its hyperthreads"
)]
fn core_count(machine: &mut Machine, cores: u64) {
    machine.board.cores = cores;
}

#[given(regex = "^a machine on which (.+) is switched off$")]
fn boundary_off(machine: &mut Machine, boundary: String) {
    machine.board.missing = Some(boundary.leak());
}

#[given("a machine whose TPM has been cleared")]
fn no_record(machine: &mut Machine) {
    machine.board.record = None;
}

#[given("a machine whose TPM fails once while it takes a new record")]
fn tpm_broken(machine: &mut Machine) {
    machine.board.tpm_fails = 1;
}

#[given("the memory for tables is full of old entries for 0x3000000")]
fn old_entries(machine: &mut Machine) {
    let word = machine.board.word(TestBoard::table_at(0, 4));
    assert_eq!(word, Some(0x7000_0000_0300_00E7));
}

#[given("a known pattern is in all memory that is not the monitor's")]
fn pattern(machine: &mut Machine) {
    machine.board.pattern = Some(PATTERN);
    // A few bytes on every 16th page, and on all pages of the bricks.
    let pages = (0x100_0000..0x4000_0000).step_by(0x1_0000);
    let ranges = machine.draft.bricks.iter().flat_map(|b| &b.ranges);
    let own = ranges.flat_map(|r| (r.base..r.base + r.len).step_by(0x1000));
    for page in pages.chain(own).collect::<Vec<_>>() {
        machine.board.put(page + 0xFF0, &[PATTERN; 16]);
    }
    let draft = machine.draft.clone();
    machine.put_programs(&draft);
}

#[given("wiping is switched off")]
fn no_wiping(machine: &mut Machine) {
    machine.board.wipe_works = false;
}

#[given(expr = "a monitor for the machine {string}")]
fn monitor_for(machine: &mut Machine, text: String) {
    machine.board.identity.machine = name(&text);
}

#[given("a monitor that contains the plan key of the owner")]
fn owners_key(machine: &mut Machine) {
    assert_eq!(machine.board.identity.key, public(&KEY));
}

#[given("a monitor with a new plan key, and a record of plan 42 for the old key")]
fn new_key(machine: &mut Machine) {
    let old = Draft {
        key: OLD_KEY,
        ..good(42)
    };
    machine.board.record = Some(TestBoard::record_of(42, &old.signed(), public(&OLD_KEY)));
}

// ---- Given: the plan

#[given("a plan with these regions")]
fn regions(machine: &mut Machine, step: &Step) {
    let table = step.table.as_ref().expect("a table of regions");
    assert_eq!(table.rows[0], ["owner", "base", "length"]);
    for row in &table.rows[1..] {
        let memory = range(number(&row[1]), number(&row[2]), 0, Vec::new());
        machine.add(&row[0], vec![memory]);
    }
}

#[given(expr = "a plan that gives {string} a region of {word} at {word}")]
fn one_region(machine: &mut Machine, brick: String, len: String, base: String) {
    let memory = range(number(&base), number(&len), 0, Vec::new());
    machine.add(&brick, vec![memory]);
}

#[given(regex = r#"^a plan that gives "(\w+)" a region of (\w+) at (\w+), where the .+ is$"#)]
fn region_over(machine: &mut Machine, brick: String, len: String, base: String) {
    one_region(machine, brick, len, base);
}

#[given(expr = "brick {string} sees {word} bytes at {word} of the machine at {word}")]
fn sees(machine: &mut Machine, brick: String, len: String, base: String, start: String) {
    machine.add(&brick, Vec::new());
    also_sees(machine, len, base, start);
}

#[given(expr = "it sees {word} bytes at {word} of the machine at {word}")]
fn also_sees(machine: &mut Machine, len: String, base: String, start: String) {
    let memory = range(number(&base), number(&len), number(&start), Vec::new());
    let brick = machine.draft.bricks.last_mut().expect("a brick");
    brick.ranges.push(memory);
}

#[given(expr = "brick {string} sees a page with its own tables of level {int}")]
fn sees_tables(machine: &mut Machine, brick: String, level: usize) {
    let page = range(TestBoard::table_at(0, level), 4096, 0, Vec::new());
    machine.add(&brick, vec![page]);
}

#[given(expr = "a plan that gives core {int} to {string} and core {int} to {string}")]
fn one_core_each(machine: &mut Machine, a: u64, one: String, b: u64, other: String) {
    some_cores(machine, (a, 1), &one, (b, 1), &other);
}

#[given(expr = "a plan that gives {int} cores to {string} and the {int} after them to {string}")]
fn many_cores(machine: &mut Machine, a: u64, one: String, b: u64, other: String) {
    some_cores(machine, (0, a), &one, (a, b), &other);
}

#[given(expr = "it also gives the {int} after them to {string}")]
fn cores_after(machine: &mut Machine, cores: u64, name: String) {
    let last = machine.draft.bricks.last().expect("a brick");
    let first = last.first_core + last.cores;
    third(machine, first, name);
    machine.draft.bricks.last_mut().expect("a brick").cores = cores;
}

#[given("a machine with 32 cores and a plan with 32 bricks and 256 regions, each with a program")]
fn largest(machine: &mut Machine) {
    machine.board.cores = 32;
    for i in 0..32 {
        let base = 0x100_0000 + i * 0x10_0000;
        let ranges = (0..8).map(|j| {
            let text = program("a small one", i * 8 + j);
            range(base + j * 0x2000, 0x2000, j * 0x2000, text)
        });
        machine.add(&format!("brick-{i}"), ranges.collect());
    }
    assert_eq!(machine.draft.signed().len(), plan::LONGEST);
    let draft = machine.draft.clone();
    machine.put_programs(&draft);
}

#[given(expr = "it also gives core {int} to {string}")]
fn third(machine: &mut Machine, core: u64, name: String) {
    machine.add(&name, vec![range(0x300_0000, 0x1000, 0, Vec::new())]);
    let brick = machine.draft.bricks.last_mut().expect("a brick");
    brick.first_core = core;
}

fn some_cores(machine: &mut Machine, a: (u64, u64), one: &str, b: (u64, u64), other: &str) {
    for (name, (first, cores), base) in [(one, a, 0x100_0000), (other, b, 0x200_0000)] {
        machine.add(name, vec![range(base, 0x1000, 0, Vec::new())]);
        let brick = machine.draft.bricks.last_mut().expect("a brick");
        (brick.first_core, brick.cores) = (first, cores);
    }
}

#[given("a signed plan that would be accepted")]
fn good_plan(machine: &mut Machine) {
    machine.draft = good(43);
    let draft = machine.draft.clone();
    machine.put_programs(&draft);
}

#[given("plan 43 is signed, complete and for this machine and monitor")]
fn good_43(machine: &mut Machine) {
    good_plan(machine);
}

#[given(expr = "a signed plan in which two bricks are called {string}")]
fn two_names(machine: &mut Machine, name: String) {
    machine.draft = good(43);
    machine.draft.bricks[0].name.clone_from(&name);
    machine.draft.bricks[2].name = name;
}

#[given(
    regex = "^a signed plan that (names another monitor|names no monitor|says process mode|does not say which mode)$"
)]
fn not_for_it(machine: &mut Machine, problem: String) {
    good_plan(machine);
    match problem.as_str() {
        "names another monitor" => machine.draft.monitor[31] ^= 1,
        "names no monitor" => machine.draft.monitor = [0; 32],
        "says process mode" => machine.draft.mode = 2,
        _ => machine.draft.mode = 0,
    }
}

#[given(regex = "^plan 7 is signed with (both keys|only the new key|only the old key)$")]
fn plan_7(machine: &mut Machine, keys: String) {
    machine.draft = good(7);
    match keys.as_str() {
        "both keys" => machine.draft.second_key = Some(OLD_KEY),
        "only the new key" => {}
        _ => machine.draft.key = OLD_KEY,
    }
    let draft = machine.draft.clone();
    machine.put_programs(&draft);
}

// ---- Given: what is on the disk

#[given(regex = r"^plan (\d+) (?:is|was) the last one accepted$")]
fn last(machine: &mut Machine, number: u64) {
    let signed = good(number).signed();
    machine.board.record = Some(TestBoard::record_of(number, &signed, public(&KEY)));
}

#[given(expr = "plan {int} in the first place on disk and plan {int} in the second")]
fn two_places(machine: &mut Machine, first: u64, second: u64) {
    for (place, number) in [first, second].into_iter().enumerate() {
        let draft = good(number);
        machine.store(place, &draft);
        machine.others.push(draft);
    }
}

#[given("plan 42 is in force")]
fn in_force(machine: &mut Machine) {
    last(machine, 42);
    let draft = good(42);
    machine.store(0, &draft);
    machine.others.push(draft.clone());
    machine.start();
    machine.runs(&draft);
}

#[given(regex = "^the power is cut, plan 43 is on the disk too, and it (.+)$")]
fn wrong_43(machine: &mut Machine, problem: String) {
    machine.board.power_cut();
    good_plan(machine);
    match problem.as_str() {
        "names another machine" => machine.draft.machine = "box-2".into(),
        "asks for more memory than there is" => machine.agent().ranges[1].len = 0x4000_0000,
        "misses one of its programs" => {
            let program = &machine.agent().ranges[0];
            let (base, nothing) = (program.base, vec![0; program.program.len()]);
            machine.board.put(base, &nothing);
        }
        "has a program larger than its memory" => {
            // It is all there, but the end is outside.
            let program = &mut machine.agent().ranges[0];
            program.program.resize(0x40_0001, 1);
            let (base, bytes) = (program.base, program.program.clone());
            machine.board.put(base, &bytes);
        }
        "does not start the control brick" => machine.draft.control = 4,
        "has a brick without memory" => machine.agent().ranges.clear(),
        "needs more tables than there are" => {
            // Each of these needs a table of level 3 of its own.
            let far = (1..=8).map(|i| range(0x3800_0000 + i * 0x1000, 0x1000, i << 39, Vec::new()));
            machine.agent().ranges.extend(far);
        }
        other => panic!("{other}"),
    }
    machine.board.places[1] = machine.draft.signed();
}

#[given(expr = "the file {string}, which was written without any code of this project")]
fn from_file(machine: &mut Machine, file: String) {
    let folder = concat!(env!("CARGO_MANIFEST_DIR"), "/tests/files/");
    let read = |name: &str| std::fs::read(format!("{folder}{name}")).expect("the file is there");
    machine.board.places[0] = read(&file);
    machine.board.identity.key = read("public.key").try_into().expect("32 bytes");
    machine.board.record = Some(Record {
        key: machine.board.identity.key,
        ..machine.board.record.expect("a record")
    });
    machine.board.put(0x200_0000, b"hello");
}

// ---- Given: something was changed

#[given("one byte of the plan is changed")]
fn plan_changed(machine: &mut Machine) {
    let mut bytes = machine.draft.signed();
    // The place of the last range, to give the brick other memory.
    let at = bytes.len() - 72 + 8 + 3;
    bytes[at] ^= 1;
    assert!(plan::read(&bytes[plan::SIGNED..]).is_some());
    machine.board.places[0] = bytes;
}

#[given("the signature is removed")]
fn unsigned(machine: &mut Machine) {
    let mut bytes = machine.draft.signed();
    bytes[..64].fill(0);
    machine.board.places[0] = bytes;
}

#[given("it is signed with a key nobody knows")]
fn unknown_key(machine: &mut Machine) {
    machine.draft.key = [99; 32];
}

#[given(regex = r#"^one byte of the (first|second) program of "(\w+)" is changed$"#)]
fn program_changed(machine: &mut Machine, which: String, brick: String) {
    let brick = machine.draft.bricks.iter().find(|b| b.name == brick);
    let program = &brick.expect("a brick").ranges[usize::from(which == "second")];
    let at = program.program.len() - 1;
    let (at, byte) = (program.base + at as u64, program.program[at]);
    machine.board.put(at, &[byte ^ 1]);
}

#[given(expr = "the program of {string} is longer than what the monitor looks at in one go")]
fn long_program(machine: &mut Machine, _brick: String) {
    let program = &mut machine.agent().ranges[0];
    let long = usize::try_from(2 * wall::PIECE + 5).expect("small");
    program.program = (1..=251).cycle().take(long).collect();
    assert!(!program.program[..long].contains(&0));
    let draft = machine.draft.clone();
    machine.put_programs(&draft);
}

#[given(expr = "other bytes right after the program of {string} and at the end of its memory")]
fn extra_bytes(machine: &mut Machine, _brick: String) {
    let ranges = machine.agent().ranges.clone();
    for r in &ranges {
        let end = r.base + r.program.len() as u64;
        for at in [end, r.base + r.len - 1] {
            machine.board.put(at, &[PATTERN]);
        }
    }
}

#[given(expr = "the name on the disk is changed to {string}, next to a plan for {string}")]
fn renamed(machine: &mut Machine, new: String, other: String) {
    machine.board.disk.insert("name".into(), new);
    good_plan(machine);
    machine.draft.machine = other;
}

#[given("another key is put on the disk, next to a plan signed with that key")]
fn other_key(machine: &mut Machine) {
    machine.board.disk.insert("key".into(), "another".into());
    good_plan(machine);
    machine.draft.key = [99; 32];
}

#[given(regex = "^a monitor whose key is (.+), and a plan that such a key accepts from anybody$")]
fn weak_key(machine: &mut Machine, key: String) {
    let mut one = [0; 32];
    one[0] = 1;
    let key = if key == "the one" { one } else { [0; 32] };
    machine.board.identity.key = key;
    let last = machine.board.record.expect("a record");
    machine.board.record = Some(Record { key, ..last });
    // Nobody knows a secret for this key, and nobody needs one.
    let forged = (43..200).find_map(|number| {
        machine.draft.number = number;
        let mut bytes = machine.draft.signed();
        let mut signature = [0; 64];
        signature[..32].copy_from_slice(&one);
        libcrux_ed25519::verify(&bytes[plan::SIGNED..], &key, &signature).ok()?;
        bytes[..64].copy_from_slice(&signature);
        Some(bytes)
    });
    machine.board.places[0] = forged.expect("the library takes one of them");
}

// ---- When

#[when("the machine starts with that plan")]
fn starts_with(machine: &mut Machine) {
    if machine.board.places[0].is_empty() {
        machine.board.places[0] = machine.draft.signed();
    }
    machine.start();
}

#[when("the machine starts")]
fn starts(machine: &mut Machine) {
    machine.start();
}

#[when("the machine starts again")]
fn starts_again(machine: &mut Machine) {
    machine.start();
}

#[when("the power is cut")]
fn power_cut(machine: &mut Machine) {
    machine.board.power_cut();
    // The boot loader puts the programs back into memory.
    for draft in machine.others.clone() {
        machine.put_programs(&draft);
    }
}

#[when("the power is cut and the disk is put back to the state with plan 41")]
fn disk_put_back(machine: &mut Machine) {
    machine.board.power_cut();
    machine.store(0, &good(41));
}

#[when("the power is cut and another plan 42 is on the disk")]
fn another_42(machine: &mut Machine) {
    machine.board.power_cut();
    let mut other = good(42);
    other.bricks[2].name = "other".into();
    machine.store(0, &other);
}

#[when(regex = "^(a core|a device) follows every word in them$")]
fn walked(machine: &mut Machine, walker: String) {
    let walker = if walker == "a core" {
        Walker::Core
    } else {
        Walker::Device
    };
    let root = machine.running(&machine.draft.bricks[0]).root;
    machine.walked = walk(|at| machine.board.word(at), root, walker);
}

// ---- Then

#[then("the plan is accepted")]
fn accepted(machine: &mut Machine) {
    assert_eq!(machine.board.said, [""; 0]);
    machine.recorded(&machine.draft);
    machine.runs(&machine.draft);
}

#[then(regex = "^(?:the plan is refused|no brick runs) because (.+)$")]
fn refused(machine: &mut Machine, reason: String) {
    machine.nothing_runs();
    machine.said(&reason);
}

#[then(regex = "^plan 7 is (accepted|refused because .+)$")]
fn answer_7(machine: &mut Machine, answer: String) {
    match answer.strip_prefix("refused because ") {
        Some(reason) => refused(machine, reason.into()),
        None => accepted(machine),
    }
}

#[then("plan 43 is accepted and recorded")]
fn accepted_43(machine: &mut Machine) {
    assert_eq!(machine.board.record.map(|r| r.number), Some(43));
    assert_eq!(machine.board.recorded, 1);
    assert!(!machine.board.running.is_empty());
}

#[then("its bricks run, each on its own cores and with its own memory")]
fn bricks_run(machine: &mut Machine) {
    accepted(machine);
}

#[then(expr = "{string} runs on cores {int} to {int} with {word} bytes at {word}")]
fn runs_there(machine: &mut Machine, _name: String, a: u64, b: u64, len: String, base: String) {
    let [running] = &machine.board.running[..] else {
        panic!("one brick runs")
    };
    assert_eq!((running.first_core, running.cores), (a, b - a + 1));
    exactly(
        &running.pages,
        &[range(number(&base), number(&len), 0, Vec::new())],
    );
    let content = machine.board.not_empty(number(&base), number(&len));
    assert!(content.iter().map(|(_, byte)| byte).eq(b"hello"));
}

#[then(expr = "the bricks of plan {int} run")]
fn bricks_of(machine: &mut Machine, number: u64) {
    machine.runs(&good(number));
}

#[then(expr = "plan {int} is recorded")]
fn is_recorded(machine: &mut Machine, number: u64) {
    machine.recorded(&good(number));
}

#[then(regex = "^plan 43 is refused because (.+)$")]
fn refused_43(machine: &mut Machine, reason: String) {
    assert_eq!(machine.board.said, [reason]);
}

#[then("plan 42 is still in force")]
fn still_42(machine: &mut Machine) {
    machine.recorded(&good(42));
    machine.runs(&good(42));
}

#[then("each page of its regions leads to its own place, to read, write and run")]
fn leads_inside(machine: &mut Machine) {
    exactly(&machine.walked.0, &machine.draft.bricks[0].ranges);
}

#[then("no other address leads anywhere")]
fn leads_nowhere(machine: &mut Machine) {
    for page in &machine.walked.0 {
        let inside =
            |r: &DraftRange| r.start <= page.guest && page.guest + page.size <= r.start + r.len;
        let ranges = &machine.draft.bricks[0].ranges;
        assert!(ranges.iter().any(inside), "{page:?}");
    }
}

/// The words of the first brick's tables, level 1 first.
fn words(machine: &Machine) -> [&[u64]; 4] {
    let root = machine.running(&machine.draft.bricks[0]).root;
    machine.board.set_of(root)
}

#[then("nothing else is left in the memory for its tables")]
fn nothing_left(machine: &mut Machine) {
    let all = words(machine).concat();
    let left = all.iter().filter(|word| **word != 0).count();
    assert_eq!(left, machine.walked.1);
}

/// The words that point to a table, by the level they are in.
fn links(machine: &Machine) -> [Vec<u64>; 4] {
    let link = |word: &u64| word & 1 != 0 && word >> 9 & 7 != 0;
    words(machine).map(|words| words.iter().copied().filter(link).collect())
}

#[then("each entry that points to a table points to memory for the level below")]
fn levels_match(machine: &mut Machine) {
    let root = machine.running(&machine.draft.bricks[0]).root;
    let set = (0..wall::SETS).find(|set| TestBoard::table_at(*set, 4) == root);
    let set = set.expect("a set of tables");
    for (i, words) in links(machine).iter().enumerate() {
        for word in words {
            let area = TestBoard::table_at(set, i)..TestBoard::table_at(set, i + 1);
            assert!(area.contains(&(word & 0x000F_FFFF_FFFF_F000)), "{word:#x}");
            assert_eq!(word >> 9 & 7, i as u64, "{word:#x}");
        }
    }
}

#[then("there are such entries on levels 2, 3 and 4")]
fn levels_used(machine: &mut Machine) {
    let found = links(machine).map(|words| !words.is_empty());
    assert_eq!(found, [false, true, true, true]);
}

/// All that a brick finds, in the order of its ranges.
fn finds(machine: &Machine, brick: &DraftBrick) -> bool {
    machine.running(brick);
    brick.ranges.iter().all(|r| {
        let there = machine.board.not_empty(r.base, r.len);
        there
            .into_iter()
            .eq((r.base..).zip(r.program.iter().copied()))
    })
}

#[then(expr = "{string} finds its program and nothing else")]
fn finds_program(machine: &mut Machine, _brick: String) {
    let agent = machine.agent().clone();
    assert!(!agent.ranges[0].program.is_empty() && finds(machine, &agent));
    // The hole between two usable stretches is not the monitor's to touch.
    accepted(machine);
}

#[then("no brick finds the pattern, and it is nowhere in the memory for bricks")]
fn no_pattern(machine: &mut Machine) {
    for brick in &machine.draft.bricks {
        assert!(finds(machine, brick));
    }
    for Stretch { base, len } in &machine.board.usable {
        let left = machine.board.not_empty(*base, *len);
        assert!(left.iter().all(|(_, byte)| *byte != PATTERN));
    }
}

#[then(expr = "{string} finds the pattern")]
fn finds_pattern(machine: &mut Machine, _brick: String) {
    let agent = machine.agent().clone();
    machine.running(&agent);
    let mut there = agent.ranges.iter();
    assert!(there.any(|r| {
        let content = machine.board.not_empty(r.base, r.len);
        content.iter().any(|(_, byte)| *byte == PATTERN)
    }));
}

fn main() {
    let features = concat!(env!("CARGO_MANIFEST_DIR"), "/../../specs/features");
    let run = Machine::cucumber()
        .with_writer(writer::Basic::stdout().summarized())
        .fail_on_skipped()
        .filter_run(features, |_, _, scenario| {
            scenario.tags.iter().any(|tag| tag == "runs")
        });
    let result = futures::executor::block_on(run);
    let failed = writer::Stats::execution_has_failed(&result);
    let ran = result.scenarios_stats().passed;
    assert!(!failed && ran > 0, "{ran} scenarios passed, or some failed");
}
