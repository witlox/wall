//! The steps between a signed plan and running bricks. Section 1 of
//! `specs/architecture/architecture.md` explains them.
#![no_std]
#![forbid(unsafe_code)]

mod board;
mod bricks;
mod changes;
mod check;
pub mod kernel;
mod refusal;
mod trust;

pub use board::{Board, Identity, PIECE, Record, SETS};
pub use refusal::Refusal;

use bricks::Bricks;
use plan::{LONGEST, SIGNED, claimed_number};

/// What the monitor remembers.
#[derive(Debug)]
pub struct State {
    bricks: Bricks,
    /// The monitor's own copies of the two stored plans.
    copies: [[u8; LONGEST]; 2],
}

impl State {
    /// Nothing runs. It is large, so the monitor keeps it in a `static`.
    #[must_use]
    #[allow(clippy::large_stack_arrays)]
    pub const fn new() -> Self {
        Self {
            bricks: Bricks::new(),
            copies: [[0; LONGEST]; 2],
        }
    }
}

impl Default for State {
    fn default() -> Self {
        Self::new()
    }
}

/// The machine has started. Starts the bricks of the newest acceptable plan
/// (`I-S3`), and tells the board about everything it refuses.
///
/// # Errors
/// The last [`Refusal`]. No brick runs then.
pub fn boot(board: &mut impl Board, state: &mut State) -> Result<(), Refusal> {
    let answer = first(board, state);
    if let Err(refusal) = &answer {
        board.say(refusal);
    }
    answer
}

fn first(board: &mut impl Board, state: &mut State) -> Result<(), Refusal> {
    if let Some(name) = board.missing_boundary() {
        return Err(Refusal::Boundary(name));
    }
    board.cut_off_devices();
    let last = board.record().ok_or(Refusal::NoRecord)?;
    let State { bricks, copies } = state;
    let [first, second] = copies;
    let ends = [board.stored(0, first), board.stored(1, second)];
    let plans = [&first[..ends[0]], &second[..ends[1]]];
    let number = |bytes: &[u8]| bytes.get(SIGNED..).map_or(0, claimed_number);
    let newest = usize::from(number(plans[0]) < number(plans[1]));
    let (newest, other) = (plans[newest], plans[1 - newest]);
    match accept(newest, &last, true, bricks, board) {
        // Whether the TPM has the new plan is not known, so the other one is
        // not tried.
        Err(refusal) if refusal != Refusal::RecordFailed && !other.is_empty() => {
            board.say(&refusal);
            accept(other, &last, true, bricks, board)
        }
        answer => answer,
    }
}

/// All steps for one plan. When it is refused, nothing has changed but tables that
/// no brick uses.
fn accept(
    bytes: &[u8],
    last: &Record,
    again: bool,
    bricks: &mut Bricks,
    board: &mut impl Board,
) -> Result<(), Refusal> {
    if bytes.is_empty() {
        return Err(Refusal::NoPlan);
    }
    let signed = trust::trust(bytes, &board.identity(), last)?.read()?;
    let checked = check::check(&signed, last, again, bricks, board)?;
    let in_force = checked.programs(board)?.record(board)?;
    bricks::follow(in_force, board);
    Ok(())
}
