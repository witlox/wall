//! Builds the page tables of one brick. Its cores and its devices walk the
//! same ones (`I-D7`).
#![no_std]
#![forbid(unsafe_code)]

pub mod kernel;

use region::kernel::{region_fits, regions_disjoint};

/// One page table.
pub type Table = [u64; 512];

/// The brick sees the memory `[base, base + len)` of the machine at `start`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Region {
    /// First address in the machine.
    pub base: u64,
    /// Length in bytes.
    pub len: u64,
    /// First address as the brick sees it.
    pub start: u64,
}

/// The memory for this brick's tables of one level, which nothing else uses
/// (`I-M5`).
#[derive(Debug)]
pub struct Level<'a> {
    /// Address in the machine of `tables`, also when there are none. Take it
    /// from the pointer, so that the compiler knows that the words are used.
    pub at: u64,
    /// The tables.
    pub tables: &'a mut [Table],
}

/// Why a brick does not start. The numbers are positions in the regions.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Refusal {
    /// The region is empty, or the brick would see it at 2^48 or above.
    OutOfRange(usize),
    /// The brick would see two regions at the same address.
    Meet(usize, usize),
    /// The region covers memory for the tables.
    CoversTables(usize),
    /// A part of the region is not a whole page.
    NotWhole(usize),
    /// There is no memory left for tables of this level.
    TooFewTables(u64),
    /// The memory for the tables is not usable: not whole tables, out of
    /// reach, or shared between two levels.
    BadTables,
}

/// The first address that four levels cannot name.
const END: u64 = 1 << 48;

/// Fills the tables so that the brick reaches its regions and nothing else,
/// and returns the address of its table of level 4. `levels[0]` is level 1.
///
/// The caller sees to what this function cannot:
/// - each [`Level::at`] is where its tables really are;
/// - `regions` are the ones that [`region::admit`] accepted, together with the
///   memory of these tables and all else in use (`I-M2`, `I-M3`, `I-E1`);
/// - none of them covers registers that are not this brick's (`I-E5`);
/// - cores and devices of an earlier brick have stopped using this memory, and
///   nothing remembers its old words (`I-R2`);
/// - after a refusal, nothing uses the tables. Some words may be in them.
///
/// # Errors
/// The first [`Refusal`] found. The brick must not start then (`I-M7`).
pub fn build(regions: &[Region], levels: &mut [Level<'_>; 4]) -> Result<u64, Refusal> {
    for level in levels.iter_mut() {
        level.tables.as_flattened_mut().fill(0);
    }
    for (i, a) in levels.iter().enumerate() {
        for b in &levels[i + 1..] {
            if !regions_disjoint(a.at, bytes(a), b.at, bytes(b)) {
                return Err(Refusal::BadTables);
            }
        }
    }
    if levels[3].tables.is_empty() {
        return Err(Refusal::TooFewTables(4));
    }
    // No entry points to the table of level 4, so `link` has not seen it.
    let root = levels[3].at;
    if kernel::link(4, root, root, 4096) == 0 {
        return Err(Refusal::BadTables);
    }
    let mut used = [0, 0, 0, 1];
    for (i, r) in regions.iter().enumerate() {
        if !region_fits(r.start, r.len, END) {
            return Err(Refusal::OutOfRange(i));
        }
        for (j, other) in regions[..i].iter().enumerate() {
            if !regions_disjoint(other.start, other.len, r.start, r.len) {
                return Err(Refusal::Meet(j, i));
            }
        }
        for level in levels.iter() {
            if !regions_disjoint(level.at, bytes(level), r.base, r.len) {
                return Err(Refusal::CoversTables(i));
            }
        }
        let mut guest = r.start;
        while guest < r.start + r.len {
            // The largest page that `leaf` allows here.
            let large = kernel::leaf(2, guest, r.start, r.len, r.base);
            let (level, size, word) = if large == 0 {
                let small = kernel::leaf(1, guest, r.start, r.len, r.base);
                (1, 1 << 12, small)
            } else {
                (2, 1 << 21, large)
            };
            if word == 0 {
                return Err(Refusal::NotWhole(i));
            }
            put(levels, &mut used, level, guest, word)?;
            guest += size;
        }
    }
    Ok(root)
}

const fn bytes(level: &Level<'_>) -> u64 {
    level.tables.len() as u64 * 4096
}

/// Stores `word` for `guest` in a table of level `to`, and adds the tables on
/// the way there.
fn put(
    levels: &mut [Level<'_>; 4],
    used: &mut [usize; 4],
    to: usize,
    guest: u64,
    word: u64,
) -> Result<(), Refusal> {
    let mut table = 0;
    for level in (to + 1..=4).rev() {
        let below = &levels[level - 2];
        let (area, area_len) = (below.at, bytes(below));
        let entry = &mut levels[level - 1].tables[table][slot(level, guest)];
        if *entry == 0 {
            let next = used[level - 2];
            let at = area + next as u64 * 4096;
            if next as u64 * 4096 == area_len {
                return Err(Refusal::TooFewTables(level as u64 - 1));
            }
            *entry = kernel::link(level as u64, at, area, area_len);
            if *entry == 0 {
                return Err(Refusal::BadTables);
            }
            used[level - 2] += 1;
            table = next;
        } else {
            table = index(*entry, area);
        }
    }
    levels[to - 1].tables[table][slot(to, guest)] = word;
    Ok(())
}

/// Which entry of a table of this level is for `guest`.
#[allow(clippy::cast_possible_truncation)] // less than 512
const fn slot(level: usize, guest: u64) -> usize {
    (guest >> (3 + 9 * level) & 511) as usize
}

/// Which table of the level below an entry points to.
#[allow(clippy::cast_possible_truncation)] // an index into memory we hold
const fn index(entry: u64, area: u64) -> usize {
    (((entry & 0x000F_FFFF_FFFF_F000) - area) / 4096) as usize
}

#[cfg(test)]
mod tests {
    use super::*;

    const FAR: Region = Region {
        base: 0x200_0000,
        len: 0x1000,
        start: 0x80_0000_0000,
    };
    const NEAR: Region = Region {
        base: 0x300_0000,
        len: 0x1000,
        start: 0,
    };

    /// Builds with `tables[i]` tables for level `i + 1`.
    #[allow(clippy::large_stack_arrays)] // 32 KB, in a test
    fn try_build(at: [u64; 4], tables: [usize; 4], regions: &[Region]) -> Result<u64, Refusal> {
        let mut memory = [[[0; 512]; 2]; 4];
        let mut each = memory.iter_mut().zip(at).zip(tables);
        let mut levels = core::array::from_fn(|_| {
            let ((tables, at), count) = each.next().expect("four levels");
            Level {
                at,
                tables: &mut tables[..count],
            }
        });
        build(regions, &mut levels)
    }

    const AT: [u64; 4] = [0x10000, 0x20000, 0x30000, 0x40000];

    #[test]
    fn the_table_of_level_4_is_where_the_walk_starts() {
        assert_eq!(try_build(AT, [2; 4], &[NEAR, FAR]), Ok(0x40000));
    }

    #[test]
    fn too_few_tables_is_refused_with_the_level() {
        for level in 1..=3 {
            let mut tables = [2; 4];
            tables[level - 1] = 1;
            let answer = try_build(AT, tables, &[NEAR, FAR]);
            assert_eq!(answer, Err(Refusal::TooFewTables(level as u64)));
        }
        assert_eq!(
            try_build(AT, [2, 2, 2, 0], &[]),
            Err(Refusal::TooFewTables(4))
        );
    }

    #[test]
    fn tables_at_impossible_places_are_refused() {
        for level in 0..4 {
            for bad in [AT[level] + 8, 1 << 52, 0xFFFF_FFFF_FFFF_F000] {
                let mut at = AT;
                at[level] = bad;
                let answer = try_build(at, [2; 4], &[NEAR]);
                assert_eq!(
                    answer,
                    Err(Refusal::BadTables),
                    "level {} at {bad:#x}",
                    level + 1
                );
            }
        }
    }

    #[test]
    fn levels_that_share_memory_are_refused() {
        for at in [
            [0x10000, 0x11000, 0x30000, 0x40000],
            [0x10000, 0x20000, 0x11000, 0x40000],
            [0x10000, 0x20000, 0x30000, 0x11000],
        ] {
            assert_eq!(try_build(at, [2; 4], &[NEAR]), Err(Refusal::BadTables));
        }
    }

    #[test]
    fn regions_that_are_not_neighbours_in_the_list_are_compared() {
        let again = Region {
            base: 0x400_0000,
            ..FAR
        };
        let answer = try_build(AT, [2; 4], &[FAR, NEAR, again]);
        assert_eq!(answer, Err(Refusal::Meet(0, 2)));
        let answer = try_build(AT, [2; 4], &[NEAR, FAR, again]);
        assert_eq!(answer, Err(Refusal::Meet(1, 2)));
    }

    #[test]
    fn an_empty_region_is_refused() {
        let empty = Region { len: 0, ..NEAR };
        assert_eq!(try_build(AT, [2; 4], &[empty]), Err(Refusal::OutOfRange(0)));
    }

    #[test]
    fn a_region_that_is_not_whole_pages_in_the_machine_is_refused() {
        for (base, len) in [(0x300_0800, 0x1000), (0x300_0800, 0x20_0000)] {
            let region = Region {
                base,
                len,
                start: 0,
            };
            assert_eq!(try_build(AT, [2; 4], &[region]), Err(Refusal::NotWhole(0)));
        }
    }

    #[test]
    fn a_large_page_needs_a_large_page_in_the_machine() {
        assert_ne!(kernel::leaf(2, 0, 0, 0x20_0000, 0x20_0000), 0);
        assert_eq!(kernel::leaf(2, 0, 0, 0x20_0000, 0x20_1000), 0);
    }

    #[test]
    fn memory_that_fits_large_pages_needs_no_table_of_level_1() {
        let region = Region {
            base: 0x200_0000,
            len: 0x40_0000,
            start: 0,
        };
        assert_eq!(try_build(AT, [0, 1, 1, 1], &[region]), Ok(0x40000));
    }

    #[test]
    fn a_page_or_table_below_its_place_maps_nothing() {
        assert_eq!(kernel::leaf(1, 0x1000, 0x2000, 0x1000, 0x5000), 0);
        assert_eq!(kernel::leaf(2, 0, 0x20_0000, 0x20_0000, 0x40_0000), 0);
        assert_eq!(kernel::link(2, 0xF000, 0x10000, 0x1000), 0);
    }
}
