//! Builds the page tables of one brick. Its cores and its devices walk the
//! same ones (`I-D7`).
#![no_std]
#![forbid(unsafe_code)]

pub mod kernel;

use region::Accepted;
use region::kernel::regions_disjoint;

/// One page table.
pub type Table = [u64; 512];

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

/// Why a brick does not start. The numbers are positions in the plan.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Refusal {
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

/// Fills the tables so that `brick` reaches its regions and nothing else, and
/// returns the address of its table of level 4. `levels[0]` is level 1.
///
/// The regions were accepted before, so they are whole pages, apart, and at
/// addresses that four levels can name.
///
/// The caller sees to what this function cannot:
/// - each [`Level::at`] is where its tables really are;
/// - [`region::admit`] knew all other memory of the monitor (`I-M3`);
/// - no region covers registers that are not this brick's (`I-E5`);
/// - cores and devices of an earlier brick have stopped using this memory, and
///   nothing remembers its old words (`I-R2`);
/// - after a refusal, nothing uses the tables. Some words may be in them.
///
/// # Errors
/// The first [`Refusal`] found. The brick must not start then (`I-M7`).
pub fn build(
    accepted: Accepted<'_>,
    brick: usize,
    levels: &mut [Level<'_>; 4],
) -> Result<u64, Refusal> {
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
    for (i, r) in accepted.of(brick) {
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

    use region::{Region, Stretch, admit};

    const FAR: Region = Region {
        brick: 0,
        base: 0x200_0000,
        len: 0x1000,
        start: 0x80_0000_0000,
    };
    const NEAR: Region = Region {
        brick: 0,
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
        let all = Stretch {
            base: 0,
            len: 1 << 52,
        };
        let own = Stretch {
            base: 1 << 51,
            len: 4096,
        };
        let accepted = admit(regions, &[all], own).expect("good regions");
        build(accepted, 0, &mut levels)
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
    fn regions_of_another_brick_are_left_out() {
        let other = Region { brick: 1, ..FAR };
        // With one table on each level, there is no room for the second region.
        assert_eq!(try_build(AT, [1; 4], &[other, NEAR]), Ok(0x40000));
        assert!(try_build(AT, [1; 4], &[FAR, NEAR]).is_err());
    }

    #[test]
    fn a_region_over_the_tables_is_refused_with_its_place_in_the_plan() {
        let other = Region { brick: 1, ..FAR };
        let bad = Region {
            base: AT[2] + 4096,
            ..NEAR
        };
        let answer = try_build(AT, [2; 4], &[other, bad]);
        assert_eq!(answer, Err(Refusal::CoversTables(1)));
    }

    #[test]
    fn a_large_page_needs_a_large_page_in_the_machine() {
        assert_ne!(kernel::leaf(2, 0, 0, 0x20_0000, 0x20_0000), 0);
        assert_eq!(kernel::leaf(2, 0, 0, 0x20_0000, 0x20_1000), 0);
    }

    #[test]
    fn memory_that_fits_large_pages_needs_no_table_of_level_1() {
        let region = Region {
            brick: 0,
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

    #[test]
    fn a_page_or_table_past_the_end_maps_nothing() {
        assert_eq!(kernel::leaf(1, 0x2000, 0, 0x2800, 0x5000), 0);
        assert_ne!(kernel::leaf(1, 0x1000, 0, 0x2800, 0x5000), 0);
        assert_eq!(kernel::link(2, 0x11000, 0x10000, 0x1000), 0);
    }
}
