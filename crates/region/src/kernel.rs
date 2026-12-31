//! The two decisions about memory ranges that isolation rests on (`I-E1`,
//! `I-M2`): whether a range lies inside the machine, and whether two ranges
//! have no address in common.
//!
//! No dependencies and scalars only, so Anneal proves the compiled bodies in
//! place (`verification/region_kernel`). [`crate::admit`] calls them, and so does
//! `build` in `crates/tables`.

/// Whether `[base, base + len)` is not empty and ends at or below `limit`.
/// Written without `base + len`, which could wrap.
#[must_use]
pub const fn region_fits(base: u64, len: u64, limit: u64) -> bool {
    if len == 0 || limit < len {
        false
    } else {
        base <= limit - len
    }
}

/// Whether `[a, a + a_len)` and `[b, b + b_len)` have no address in common.
/// May refuse two ranges when one of them is empty; never accepts an overlap.
#[must_use]
pub const fn regions_disjoint(a: u64, a_len: u64, b: u64, b_len: u64) -> bool {
    if b < a {
        b_len <= a - b
    } else {
        a_len <= b - a
    }
}
