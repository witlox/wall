//! What a plan does to the bricks (`I-S4`, `I-S9`, `I-S17`): whether it counts
//! now, and which bricks end and start when it is in force.
//!
//! No dependencies and scalars only, so Anneal proves the compiled bodies in
//! place (`verification/wall_kernel`).

/// Whether a plan with this `number` may be accepted now (`I-S4`, `I-S17`).
/// `last` is the number of the last accepted plan, and `same` says that this is
/// that plan. `again` allows it once more: at boot, and when the control brick
/// has to come back. If `last` was not counted for the plan key of this monitor
/// (`ours`), only the signatures of `both` keys count.
#[must_use]
#[allow(clippy::fn_params_excessive_bools)] // four facts, and Anneal takes no struct
pub const fn plan_counts(
    number: u64,
    last: u64,
    same: bool,
    again: bool,
    ours: bool,
    both: bool,
) -> bool {
    if !ours {
        both
    } else if last < number {
        true
    } else if number != last {
        false
    } else if same {
        again
    } else {
        false
    }
}

/// Whether a brick ends when a new plan is in force (`I-S9`): it `runs`, and the
/// plan does not have it, `named` and the `same`.
#[must_use]
pub const fn brick_ends(runs: bool, named: bool, same: bool) -> bool {
    if !runs {
        false
    } else if named {
        !same
    } else {
        true
    }
}

/// Whether a brick starts when a new plan is in force (`I-S9`, `I-S6`): the plan
/// has it, and it is new. If it is the `same` as before it stays as it is, except
/// for the `control` brick, which always comes back.
#[must_use]
#[allow(clippy::fn_params_excessive_bools)] // four facts, and Anneal takes no struct
pub const fn brick_starts(runs: bool, named: bool, same: bool, control: bool) -> bool {
    if !named {
        false
    } else if !same {
        true
    } else if control {
        !runs
    } else {
        false
    }
}
