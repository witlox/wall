//! Runs every scenario in `specs/features` that is tagged `@runs`. A step that
//! nobody wrote fails the run, and so does a run without scenarios.
#![allow(missing_docs, clippy::needless_pass_by_value)]

use cucumber::gherkin::Step;
use cucumber::{World, WriterExt, given, then, when, writer};
use region::{Refusal, Region, admit};

#[derive(Debug, Default, World)]
struct Machine {
    limit: u64,
    owners: Vec<String>,
    regions: Vec<Region>,
    answer: Option<Result<(), Refusal>>,
}

impl Machine {
    /// The answer in the words that the scenarios use.
    fn answer(&self) -> String {
        match self.answer.expect("the plan was checked") {
            Ok(()) => "accepted".into(),
            Err(Refusal::DoesNotFit(i)) => format!("\"{}\" does not fit", self.owners[i]),
            Err(Refusal::Overlap(i, j)) => {
                format!("\"{}\" and \"{}\" overlap", self.owners[i], self.owners[j])
            }
        }
    }
}

fn number(text: &str) -> u64 {
    let digits = text.strip_prefix("0x").expect("numbers start with 0x");
    u64::from_str_radix(digits, 16).expect("a hexadecimal number")
}

#[given(expr = "a machine with memory up to {word}")]
fn memory_up_to(machine: &mut Machine, limit: String) {
    machine.limit = number(&limit);
}

#[given("a plan with these regions")]
fn regions(machine: &mut Machine, step: &Step) {
    let table = step.table.as_ref().expect("a table of regions");
    assert_eq!(table.rows[0], ["owner", "base", "length"]);
    for row in &table.rows[1..] {
        machine.owners.push(row[0].clone());
        machine.regions.push(Region {
            base: number(&row[1]),
            len: number(&row[2]),
        });
    }
}

#[when("the memory of the plan is checked")]
fn check(machine: &mut Machine) {
    machine.answer = Some(admit(&machine.regions, machine.limit));
}

#[then("the plan is accepted")]
fn accepted(machine: &mut Machine) {
    assert_eq!(machine.answer(), "accepted");
}

#[then(regex = "^the plan is refused because (.+)$")]
fn refused(machine: &mut Machine, reason: String) {
    assert_eq!(machine.answer(), reason);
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
