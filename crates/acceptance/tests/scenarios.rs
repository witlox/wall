//! Runs every scenario in `specs/features` that is tagged `@runs`. A step that
//! nobody wrote fails the run, and so does a run without scenarios.
#![allow(missing_docs)]
// Steps get owned strings, and some words in a step are only there for the reader.
#![allow(clippy::needless_pass_by_value, clippy::used_underscore_binding)]

use acceptance::{AT, Page, Tables, Walker, walk};
use cucumber::gherkin::Step;
use cucumber::{World, WriterExt, given, then, when, writer};
use region::{Refusal, Region, Stretch, admit};
use tables::kernel::{leaf, link};

#[derive(Debug, Default, World)]
struct Machine {
    usable: Vec<Stretch>,
    owners: Vec<String>,
    regions: Vec<Region>,
    own: Vec<Stretch>,
    answer: Option<Result<(), Refusal>>,
    seen: Vec<Region>,
    tables: Tables,
    built: Option<Result<u64, tables::Refusal>>,
    walked: (Vec<Page>, usize),
    area: (u64, u64),
    entry: Option<u64>,
}

impl Machine {
    /// The answer in the words that the scenarios use.
    fn answer(&self) -> String {
        let owner = |i: usize| &self.owners[self.regions[i].brick];
        match self.answer.expect("the plan was checked") {
            Ok(()) => "accepted".into(),
            Err(Refusal::NotWhole(i)) => format!("{:?} is not made of whole pages", owner(i)),
            Err(Refusal::NotUsable(i)) => format!("{:?} does not fit", owner(i)),
            Err(Refusal::CoversOwn(i, _)) => format!("\"monitor\" and {:?} overlap", owner(i)),
            Err(Refusal::Overlap(i, j)) => format!("{:?} and {:?} overlap", owner(i), owner(j)),
            Err(other) => format!("{other:?}"),
        }
    }
}

fn number(text: &str) -> u64 {
    let digits = text.strip_prefix("0x").expect("numbers start with 0x");
    u64::from_str_radix(digits, 16).expect("a hexadecimal number")
}

#[given(expr = "a machine with memory up to {word}")]
fn memory_up_to(machine: &mut Machine, limit: String) {
    machine.usable.push(Stretch {
        base: 0,
        len: number(&limit),
    });
}

#[given("a plan with these regions")]
fn regions(machine: &mut Machine, step: &Step) {
    let table = step.table.as_ref().expect("a table of regions");
    assert_eq!(table.rows[0], ["owner", "base", "length"]);
    for row in &table.rows[1..] {
        let (base, len) = (number(&row[1]), number(&row[2]));
        if row[0] == "monitor" {
            machine.own.push(Stretch { base, len });
            continue;
        }
        machine.regions.push(Region {
            brick: machine.owners.len(),
            base,
            len,
            start: 0,
        });
        machine.owners.push(row[0].clone());
    }
}

#[when("the memory of the plan is checked")]
fn check(machine: &mut Machine) {
    machine.answer = Some(admit(&machine.regions, &machine.usable, &machine.own).map(|_| ()));
}

#[then("the plan is accepted")]
fn accepted(machine: &mut Machine) {
    assert_eq!(machine.answer(), "accepted");
}

#[then(regex = "^the plan is refused because (.+)$")]
fn refused(machine: &mut Machine, reason: String) {
    assert_eq!(machine.answer(), reason);
}

#[given(expr = "brick {string} sees {word} bytes at {word} of the machine at {word}")]
fn sees(machine: &mut Machine, _brick: String, len: String, base: String, start: String) {
    also_sees(machine, len, base, start);
}

#[given(expr = "it sees {word} bytes at {word} of the machine at {word}")]
fn also_sees(machine: &mut Machine, len: String, base: String, start: String) {
    machine.seen.push(Region {
        brick: 0,
        base: number(&base),
        len: number(&len),
        start: number(&start),
    });
}

#[given(expr = "brick {string} sees a page with its own tables of level {int}")]
fn sees_tables(machine: &mut Machine, _brick: String, level: usize) {
    machine.seen.push(Region {
        brick: 0,
        base: AT[level - 1],
        len: 4096,
        start: 0,
    });
}

#[given(expr = "the memory for the tables of {string} is full of entries for {word}")]
fn used_before(machine: &mut Machine, _brick: String, base: String) {
    // A 2 MB page, present, open and writable, for cores and devices.
    machine.tables = Tables::full_of(number(&base) | 0x7000_0000_0000_00E7);
}

#[when("its tables are built")]
fn built(machine: &mut Machine) {
    let all = Stretch {
        base: 0,
        len: 1 << 52,
    };
    match admit(&machine.seen, &[all], &[]) {
        Ok(accepted) => machine.built = Some(machine.tables.build(accepted)),
        Err(refusal) => machine.answer = Some(Err(refusal)),
    }
}

#[when(regex = "^(a core|a device) follows every word in them$")]
fn walked(machine: &mut Machine, walker: String) {
    let walker = if walker == "a core" {
        Walker::Core
    } else {
        Walker::Device
    };
    let root = machine.built.expect("built").expect("not refused");
    machine.walked = walk(&machine.tables.words(), root, walker);
}

#[then("each page of its regions leads to its own place, to read, write and run")]
fn leads_inside(machine: &mut Machine) {
    machine.seen.first().expect("a brick with memory");
    for r in &machine.seen {
        for offset in (0..r.len).step_by(4096) {
            let guest = r.start + offset;
            let hit = |p: &&Page| (p.guest..p.guest + p.size).contains(&guest);
            let hits: Vec<_> = machine.walked.0.iter().filter(hit).collect();
            let [page] = hits[..] else {
                panic!("{guest:#x}: {hits:?}")
            };
            assert_eq!(page.place + (guest - page.guest), r.base + offset);
            assert!(page.read && page.write && page.run, "{page:?}");
        }
    }
}

#[then("no other address leads anywhere")]
fn leads_nowhere(machine: &mut Machine) {
    for page in &machine.walked.0 {
        let inside =
            |r: &Region| r.start <= page.guest && page.guest + page.size <= r.start + r.len;
        assert!(machine.seen.iter().any(inside), "{page:?}");
    }
}

#[then("nothing else is left in the memory for its tables")]
fn nothing_left(machine: &mut Machine) {
    let words = machine.tables.words();
    let left = words.values().filter(|word| **word != 0).count();
    assert_eq!(left, machine.walked.1);
}

#[when(expr = "the entry for the page at {word} is made")]
fn one_page(machine: &mut Machine, page: String) {
    let r = machine.seen[0];
    machine.entry = Some(leaf(1, number(&page), r.start, r.len, r.base));
}

#[then("the entry is empty")]
fn empty(machine: &mut Machine) {
    assert_eq!(machine.entry, Some(0));
}

#[then(expr = "the entry for the page at {word} leads to {word}")]
fn leads_to(machine: &mut Machine, page: String, place: String) {
    one_page(machine, page);
    let entry = machine.entry.expect("made");
    assert_eq!(entry & 0x000F_FFFF_FFFF_F001, number(&place) | 1);
}

#[given(expr = "the tables of {string} are at {word} and those of {string} at {word}")]
fn areas(machine: &mut Machine, _brick: String, at: String, _other: String, there: String) {
    machine.area = (number(&at), number(&there) - number(&at));
}

#[when(expr = "an entry for {string} is made that points to {word}")]
fn one_link(machine: &mut Machine, _brick: String, table: String) {
    machine.entry = Some(link(2, number(&table), machine.area.0, machine.area.1));
}

#[then(expr = "an entry for {string} that points to {word} is not empty")]
fn good_link(machine: &mut Machine, brick: String, table: String) {
    one_link(machine, brick, table);
    assert_ne!(machine.entry, Some(0));
}

/// The words that point to a table, by the level they are in.
fn links(machine: &Machine) -> [Vec<u64>; 4] {
    std::array::from_fn(|i| {
        let words = machine.tables.memory[i].as_flattened();
        words
            .iter()
            .copied()
            .filter(|w| w & 1 != 0 && w >> 9 & 7 != 0)
            .collect()
    })
}

#[then("each entry that points to a table points to memory for the level below")]
fn levels_match(machine: &mut Machine) {
    for (i, words) in links(machine).iter().enumerate() {
        for word in words {
            let area = AT[i - 1]..AT[i - 1] + 32 * 4096;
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

#[then(regex = "^the start is refused because (.+)$")]
fn start_refused(machine: &mut Machine, reason: String) {
    use tables::Refusal::CoversTables;
    let said = match (machine.answer, machine.built) {
        (Some(Err(Refusal::NotWhole(i))), None) => format!("region {i} is not made of whole pages"),
        (Some(Err(Refusal::NotUsable(i))), None) => format!("region {i} is out of range"),
        (Some(Err(Refusal::Meet(i, j))), None) => format!("regions {i} and {j} meet"),
        (None, Some(Err(CoversTables(i)))) => format!("region {i} covers tables"),
        other => format!("{other:?}"),
    };
    assert_eq!(said, reason);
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
