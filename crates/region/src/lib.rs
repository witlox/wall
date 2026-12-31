//! Checks the memory that a plan gives out before anything is mapped.
#![no_std]
#![forbid(unsafe_code)]

pub mod kernel;
pub mod page_kernel;

/// A stretch of the machine's memory.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Stretch {
    /// First address.
    pub base: u64,
    /// Length in bytes.
    pub len: u64,
}

/// Memory that a plan gives to a brick.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Region {
    /// Which brick, by its position in the plan.
    pub brick: usize,
    /// First address in the machine.
    pub base: u64,
    /// Length in bytes.
    pub len: u64,
    /// First address as the brick sees it.
    pub start: u64,
}

/// Why a plan is refused. The numbers are positions in the lists.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Refusal {
    /// The monitor's own memory makes no sense, so nothing can be compared with
    /// it.
    BadOwn,
    /// The region is not made of whole pages, in the machine or for the brick.
    NotWhole(usize),
    /// The region is empty, not inside one stretch of usable memory, or at an
    /// address that page tables cannot hold.
    NotUsable(usize),
    /// The region covers memory of the monitor.
    CoversOwn(usize),
    /// The two regions share memory.
    Overlap(usize, usize),
    /// One brick would see the two regions at the same address.
    Meet(usize, usize),
}

/// Regions that [`admit`] accepted. Nothing else can make this.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Accepted<'a>(&'a [Region]);

impl<'a> Accepted<'a> {
    /// The regions of one brick, each with its position in the plan.
    pub fn of(self, brick: usize) -> impl Iterator<Item = (usize, &'a Region)> {
        let all = self.0.iter().enumerate();
        all.filter(move |(_, region)| region.brick == brick)
    }
}

/// The end of the addresses that an entry of a page table can hold.
const REACH: u64 = 1 << 52;

/// Accepts the memory of a plan only if each region is whole pages inside one of
/// the `usable` stretches, apart from all others and from the monitor's `own`
/// memory, and each brick sees its regions apart (`I-E1`, `I-E4`, `I-M2`,
/// `I-M3`, `I-M7`).
///
/// # Errors
/// The first [`Refusal`] found.
pub fn admit<'a>(
    regions: &'a [Region],
    usable: &[Stretch],
    own: Stretch,
) -> Result<Accepted<'a>, Refusal> {
    if !kernel::region_fits(own.base, own.len, REACH) {
        return Err(Refusal::BadOwn);
    }
    for (i, a) in regions.iter().enumerate() {
        let fits = |m: &Stretch| {
            let end = m.base.checked_add(m.len);
            end.is_some_and(|end| page_kernel::range_usable(a.base, a.len, a.start, m.base, end))
        };
        if !usable.iter().any(fits) {
            // It is refused already. This only finds the right words for it.
            let part = (a.base | a.len | a.start) % 4096;
            return Err(if part == 0 {
                Refusal::NotUsable(i)
            } else {
                Refusal::NotWhole(i)
            });
        }
        if !kernel::regions_disjoint(a.base, a.len, own.base, own.len) {
            return Err(Refusal::CoversOwn(i));
        }
        for (j, b) in regions[..i].iter().enumerate() {
            if !kernel::regions_disjoint(b.base, b.len, a.base, a.len) {
                return Err(Refusal::Overlap(j, i));
            }
            if a.brick == b.brick && !kernel::regions_disjoint(b.start, b.len, a.start, a.len) {
                return Err(Refusal::Meet(j, i));
            }
        }
    }
    Ok(Accepted(regions))
}

#[cfg(test)]
mod tests {
    use super::*;

    const PAGE: u64 = 0x1000;
    /// Pages 0 to 63 are usable, and pages 100 to 109.
    const USABLE: [Stretch; 2] = [m(0, 64), m(100, 10)];

    /// The monitor, next to the usable memory.
    const OWN: Stretch = m(64, 1);

    /// `len` pages from page `base` on.
    const fn m(base: u64, len: u64) -> Stretch {
        Stretch {
            base: base * PAGE,
            len: len * PAGE,
        }
    }

    /// Pages of a brick of its own, for each place in a list.
    const fn r(brick: usize, base: u64, len: u64) -> Region {
        Region {
            brick,
            base: base * PAGE,
            len: len * PAGE,
            start: 0,
        }
    }

    fn refusal(regions: &[Region], own: Stretch) -> Option<Refusal> {
        admit(regions, &USABLE, own).err()
    }

    #[test]
    fn neighbours_are_accepted() {
        let plan = [r(0, 1, 15), r(1, 16, 16), r(2, 32, 32), r(3, 100, 10)];
        assert_eq!(refusal(&plan, m(0, 1)), None);
    }

    #[test]
    fn one_shared_page_is_refused_in_either_order() {
        for plan in [
            [r(0, 0, 17), r(1, 16, 16)],
            [r(0, 16, 16), r(1, 0, 17)],
            [r(0, 0, 64), r(1, 16, 1)],
        ] {
            assert_eq!(refusal(&plan, OWN), Some(Refusal::Overlap(0, 1)));
        }
    }

    #[test]
    fn every_region_is_compared_with_every_other() {
        let plan = [r(0, 0, 16), r(1, 32, 16), r(2, 8, 16)];
        assert_eq!(refusal(&plan, OWN), Some(Refusal::Overlap(0, 2)));
        let plan = [r(0, 0, 16), r(1, 16, 16), r(2, 24, 16)];
        assert_eq!(refusal(&plan, OWN), Some(Refusal::Overlap(1, 2)));
    }

    #[test]
    fn every_region_is_compared_with_the_memory_of_the_monitor() {
        let plan = [r(0, 0, 16), r(1, 16, 16)];
        for (own, over) in [(m(31, 1), 1), (m(0, 1), 0), (m(15, 9), 0)] {
            assert_eq!(refusal(&plan, own), Some(Refusal::CoversOwn(over)));
        }
    }

    #[test]
    fn memory_of_the_monitor_that_makes_no_sense_is_refused() {
        for bad in [m(1, 0), m(1 << 40, 1)] {
            assert_eq!(refusal(&[], bad), Some(Refusal::BadOwn));
        }
    }

    #[test]
    fn one_brick_does_not_get_the_same_memory_twice() {
        let twice = Region {
            start: 0x10_0000,
            ..r(0, 1, 1)
        };
        let answer = refusal(&[r(0, 1, 1), twice], OWN);
        assert_eq!(answer, Some(Refusal::Overlap(0, 1)));
    }

    #[test]
    fn only_whole_pages_are_accepted() {
        let good = r(0, 1, 2);
        for bad in [
            Region {
                base: 0x1800,
                ..good
            },
            Region {
                len: 0x1800,
                ..good
            },
            Region {
                start: 0x800,
                ..good
            },
        ] {
            assert_eq!(refusal(&[good, bad], OWN), Some(Refusal::NotWhole(1)));
        }
        let empty = Region { len: 0, ..good };
        assert_eq!(refusal(&[good, empty], OWN), Some(Refusal::NotUsable(1)));
    }

    #[test]
    fn a_region_lies_inside_one_usable_stretch() {
        for bad in [r(0, 60, 5), r(0, 64, 1), r(0, 99, 2), r(0, 60, 45)] {
            assert_eq!(refusal(&[bad], OWN), Some(Refusal::NotUsable(0)));
        }
        let wraps = Stretch {
            base: PAGE,
            len: u64::MAX,
        };
        let plan = [r(0, 1, 1)];
        let answer = admit(&plan, &[wraps], OWN);
        assert_eq!(answer, Err(Refusal::NotUsable(0)));
    }

    #[test]
    fn a_region_that_tables_cannot_hold_is_refused() {
        let last = Region {
            start: (1 << 48) - PAGE,
            ..r(0, 1, 1)
        };
        assert_eq!(refusal(&[last], OWN), None);
        let bad = Region {
            len: 2 * PAGE,
            ..last
        };
        assert_eq!(refusal(&[bad], OWN), Some(Refusal::NotUsable(0)));
    }

    #[test]
    fn a_brick_sees_its_regions_apart_and_two_bricks_do_not_matter() {
        let one = r(0, 1, 2);
        let other = r(1, 10, 2);
        let again = Region {
            start: PAGE,
            ..r(0, 20, 2)
        };
        assert_eq!(refusal(&[one, other], OWN), None);
        assert_eq!(
            refusal(&[one, other, again], OWN),
            Some(Refusal::Meet(0, 2))
        );
    }

    #[test]
    fn a_brick_gets_its_own_regions_only() {
        let plan = [r(0, 1, 1), r(1, 2, 1), r(0, 3, 1)].map(|region| Region {
            start: region.base,
            ..region
        });
        let accepted = admit(&plan, &USABLE, OWN).expect("a good plan");
        assert!(accepted.of(0).eq([(0, &plan[0]), (2, &plan[2])]));
        assert!(accepted.of(2).next().is_none());
    }
}
