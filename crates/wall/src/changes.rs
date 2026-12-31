//! What a new plan does to each brick.

use crate::kernel::{brick_ends, brick_starts};
use plan::{BRICKS, Plan};

/// The bricks that end, by their position in the plan in force, and those that
/// start, by their position in the new plan (`I-S9`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Changes {
    pub ends: [bool; BRICKS],
    pub starts: [bool; BRICKS],
    /// Where a brick of the new plan is in the plan in force, if it goes on
    /// running.
    pub stays: [Option<usize>; BRICKS],
}

/// Compares each brick of `old`, of which those in `up` run, with `new`.
pub fn changes(old: &Plan, up: &[bool; BRICKS], new: &Plan) -> Changes {
    let mut answer = Changes {
        ends: [false; BRICKS],
        starts: [false; BRICKS],
        stays: [None; BRICKS],
    };
    let find = |plan: &Plan, name| plan.bricks().iter().position(|brick| brick.name == name);
    for (i, brick) in old.bricks().iter().enumerate() {
        let there = find(new, brick.name);
        let same = there.is_some_and(|there| new.same_brick(there, old, i));
        answer.ends[i] = brick_ends(up[i], there.is_some(), same);
    }
    for (i, brick) in new.bricks().iter().enumerate() {
        let before = find(old, brick.name);
        let same = before.is_some_and(|before| new.same_brick(i, old, before));
        let runs = before.is_some_and(|before| up[before]);
        let control = i as u64 == new.control;
        answer.starts[i] = brick_starts(runs, true, same, control);
        answer.stays[i] = before.filter(|_| runs && same);
    }
    answer
}

#[cfg(test)]
mod tests {
    use super::*;
    use plan::{Brick, Name};

    /// Bricks with a letter as name and that many cores. The first is `control`.
    fn plan(bricks: &[(u8, u64)]) -> Plan {
        let mut plan = Plan::new();
        for (letter, cores) in bricks {
            let mut name = [0; 32];
            name[0] = *letter;
            let name = Name::new(name).expect("a letter");
            let brick = Brick {
                name,
                first_core: 0,
                cores: *cores,
            };
            plan.add_brick(brick).expect("room");
        }
        plan
    }

    fn up(running: &[usize]) -> [bool; BRICKS] {
        core::array::from_fn(|i| running.contains(&i))
    }

    #[test]
    fn at_boot_everything_starts() {
        let new = plan(&[(b'c', 1), (b'a', 1)]);
        let answer = changes(&Plan::new(), &up(&[]), &new);
        assert_eq!((answer.ends, answer.starts), (up(&[]), up(&[0, 1])));
    }

    #[test]
    fn a_plan_keeps_changes_drops_and_adds() {
        let old = plan(&[(b'c', 1), (b'k', 1), (b'x', 1), (b'd', 1)]);
        // In another order, so that a mix-up of positions is seen.
        let new = plan(&[(b'c', 1), (b'n', 1), (b'x', 2), (b'k', 1)]);
        let answer = changes(&old, &up(&[1, 2, 3]), &new);
        assert_eq!(answer.ends, up(&[2, 3]));
        assert_eq!(answer.starts, up(&[0, 1, 2]));
        assert_eq!(answer.stays[..4], [None, None, None, Some(1)]);
    }

    #[test]
    fn what_ended_by_itself_stays_down_unless_it_is_the_control_brick() {
        let same = plan(&[(b'c', 1), (b'a', 1)]);
        let answer = changes(&same, &up(&[]), &same);
        assert_eq!((answer.ends, answer.starts), (up(&[]), up(&[0])));
        assert_eq!(answer.stays, [None; BRICKS]);
    }
}
