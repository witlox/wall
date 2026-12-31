//! The words in the page tables of a brick (`I-M1`, `I-M4`).
//!
//! No dependencies and scalars only, so Anneal proves the compiled bodies in
//! place (`verification/table_kernel`). [`crate::build`] is the only caller.
//! What each bit means is in `Spec.lean`.

/// The word that maps the page at `guest` in a table of `level`, 1 for 4 KB or
/// 2 for 2 MB. The brick sees the memory `[base, base + len)` of the machine at
/// `start`. Returns 0, which maps nothing, unless the whole page is in there.
#[must_use]
pub const fn leaf(level: u64, guest: u64, start: u64, len: u64, base: u64) -> u64 {
    if level == 1 {
        if guest < start
            || len < 0x1000
            || len - 0x1000 < guest - start
            || 0xF_FFFF_FFFF_F000 < base
            || 0xF_FFFF_FFFF_F000 - base < guest - start
            || guest & 0xFFF != 0
            || (base + (guest - start)) & 0xFFF != 0
        {
            0
        } else {
            base + (guest - start) + 0x7000_0000_0000_0067
        }
    } else if level == 2 {
        if guest < start
            || len < 0x20_0000
            || len - 0x20_0000 < guest - start
            || 0xF_FFFF_FFE0_0000 < base
            || 0xF_FFFF_FFE0_0000 - base < guest - start
            || guest & 0x1F_FFFF != 0
            || (base + (guest - start)) & 0x1F_FFFF != 0
        {
            0
        } else {
            base + (guest - start) + 0x7000_0000_0000_00E7
        }
    } else {
        0
    }
}

/// The word in a table of `level`, 2 to 4, that points to the next lower table
/// at `table`. Returns 0, which maps nothing, unless that is one whole table in
/// `[area, area + area_len)`.
#[must_use]
pub const fn link(level: u64, table: u64, area: u64, area_len: u64) -> u64 {
    if table < area
        || area_len < 0x1000
        || area_len - 0x1000 < table - area
        || table & 0xFFF != 0
        || 0xF_FFFF_FFFF_F000 < table
    {
        0
    } else if level == 2 {
        table + 0x6000_0000_0000_0227
    } else if level == 3 {
        table + 0x6000_0000_0000_0427
    } else if level == 4 {
        table + 0x6000_0000_0000_0627
    } else {
        0
    }
}
