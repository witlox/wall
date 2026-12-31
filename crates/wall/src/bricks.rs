//! Steps 6 to 8: ends bricks, wipes, and starts bricks. Nothing here may refuse.

use crate::Board;
use crate::check::InForce;
use plan::{BRICKS, Plan};
use region::Stretch;

/// The bricks of the plan in force.
#[derive(Debug)]
pub struct Bricks {
    /// The plan in force.
    pub plan: Plan,
    /// Which of its bricks have started and not ended.
    pub up: [bool; BRICKS],
    /// In which set of tables the tables of each running brick are.
    pub sets: [usize; BRICKS],
}

impl Bricks {
    /// Nothing runs.
    pub const fn new() -> Self {
        Self {
            plan: Plan::new(),
            up: [false; BRICKS],
            sets: [0; BRICKS],
        }
    }
}

/// Makes the machine as the plan says.
pub fn follow(new: InForce<'_>, board: &mut impl Board) {
    for (brick, ends) in new.old.plan.bricks().iter().zip(new.changes.ends) {
        if ends {
            board.stop(brick.first_core, brick.cores);
        }
    }
    wipe(&new, board);
    let mut up = [false; BRICKS];
    for (i, brick) in new.plan.bricks().iter().enumerate() {
        up[i] = new.changes.starts[i] || new.changes.stays[i].is_some();
        if new.changes.starts[i] {
            board.run(brick.first_core, brick.cores, new.roots[i]);
        }
    }
    let InForce {
        old, plan, sets, ..
    } = new;
    *old = Bricks {
        plan: plan.clone(),
        up,
        sets,
    };
}

/// Wipes all memory for bricks, except what a running brick has and the programs
/// of the new ones (`I-R1`, `I-R4`, `I-R5`).
fn wipe(new: &InForce<'_>, board: &mut impl Board) {
    for i in 0..board.usable().len() {
        let mut at = board.usable()[i].base;
        let end = at.saturating_add(board.usable()[i].len);
        while at < end {
            let own = core::iter::once(board.own());
            let (next, keep) = next(at, end, own.chain(kept(new)));
            if !keep {
                let len = next - at;
                board.wipe(Stretch { base: at, len });
            }
            at = next;
        }
    }
}

/// The memory of bricks that a wipe leaves alone.
fn kept<'a>(new: &'a InForce<'_>) -> impl Iterator<Item = Stretch> + 'a {
    let ranges = new.plan.regions().iter().zip(new.plan.programs());
    ranges.filter_map(|(region, program)| {
        let len = if new.changes.stays[region.brick].is_some() {
            region.len
        } else if new.changes.starts[region.brick] {
            program.len
        } else {
            return None;
        };
        Some(Stretch {
            base: region.base,
            len,
        })
    })
}

/// Goes from `at` to where something changes, `end` at the latest: the end of
/// what is kept at `at`, or else the start of the next one. Says whether the part
/// in between is kept.
fn next(at: u64, end: u64, kept: impl Iterator<Item = Stretch>) -> (u64, bool) {
    let mut start = end;
    for Stretch { base, len } in kept {
        let after = base.saturating_add(len);
        if base <= at && at < after {
            return (after.min(end), true);
        }
        if at < base && len > 0 {
            start = start.min(base);
        }
    }
    (start, false)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// All parts that would be wiped.
    fn wiped<const N: usize>(from: u64, end: u64, kept: &[(u64, u64)]) -> [(u64, u64); N] {
        let (mut parts, mut count, mut at) = ([(0, 0); N], 0, from);
        while at < end {
            let list = kept.iter().map(|(base, len)| Stretch {
                base: *base,
                len: *len,
            });
            let (to, keep) = next(at, end, list);
            assert!(to > at, "it goes forward");
            if !keep {
                parts[count] = (at, to);
                count += 1;
            }
            at = to;
        }
        assert_eq!(count, N);
        parts
    }

    #[test]
    fn everything_that_is_not_kept_is_wiped() {
        assert_eq!(wiped(10, 50, &[]), [(10, 50)]);
        // In no order, next to each other, over both ends, empty, and outside.
        let kept = [(30, 5), (0, 12), (35, 1), (45, 99), (20, 0), (60, 5)];
        assert_eq!(wiped(10, 50, &kept), [(12, 30), (36, 45)]);
        assert_eq!(wiped(10, 50, &[(20, 10), (15, 10)]), [(10, 15), (30, 50)]);
        assert_eq!(wiped(10, 50, &[(0, u64::MAX)]), []);
        assert_eq!(wiped(10, 50, &[(49, u64::MAX), (10, 1)]), [(11, 49)]);
    }
}
