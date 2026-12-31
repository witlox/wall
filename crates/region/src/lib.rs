//! Checks the memory plan of a start request before anything is mapped.
#![no_std]
#![forbid(unsafe_code)]

pub mod kernel;

/// A range of physical memory.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Region {
    /// First address.
    pub base: u64,
    /// Length in bytes.
    pub len: u64,
}

/// Why a plan is refused. The numbers are positions in the plan.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Refusal {
    /// The region is empty or reaches past the end of memory.
    DoesNotFit(usize),
    /// The two regions share an address.
    Overlap(usize, usize),
}

/// Accepts a plan only if every region fits below `limit` and no two share an
/// address (`I-E1`, `I-M2`). `plan` lists everything that is or will be in use:
/// the monitor, each running unit, each new unit and each channel, once each.
///
/// # Errors
/// The first [`Refusal`] found.
pub fn admit(plan: &[Region], limit: u64) -> Result<(), Refusal> {
    for (i, a) in plan.iter().enumerate() {
        if !kernel::region_fits(a.base, a.len, limit) {
            return Err(Refusal::DoesNotFit(i));
        }
        for (j, b) in plan.iter().enumerate().skip(i + 1) {
            if !kernel::regions_disjoint(a.base, a.len, b.base, b.len) {
                return Err(Refusal::Overlap(i, j));
            }
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    const fn r(base: u64, len: u64) -> Region {
        Region { base, len }
    }

    #[test]
    fn neighbours_are_accepted() {
        assert_eq!(admit(&[r(0, 16), r(16, 16), r(32, 32)], 64), Ok(()));
    }

    #[test]
    fn one_shared_byte_is_refused_in_either_order() {
        assert_eq!(
            admit(&[r(0, 17), r(16, 16)], 64),
            Err(Refusal::Overlap(0, 1))
        );
        assert_eq!(
            admit(&[r(16, 16), r(0, 17)], 64),
            Err(Refusal::Overlap(0, 1))
        );
        assert_eq!(
            admit(&[r(0, 64), r(16, 1)], 64),
            Err(Refusal::Overlap(0, 1))
        );
    }

    #[test]
    fn every_region_is_checked_against_every_other() {
        assert_eq!(
            admit(&[r(0, 16), r(32, 16), r(8, 16)], 64),
            Err(Refusal::Overlap(0, 2))
        );
        assert_eq!(
            admit(&[r(0, 16), r(16, 16), r(24, 16)], 64),
            Err(Refusal::Overlap(1, 2))
        );
        assert_eq!(
            admit(&[r(0, 16), r(16, 16), r(60, 8)], 64),
            Err(Refusal::DoesNotFit(2))
        );
    }

    #[test]
    fn a_region_that_would_wrap_is_refused() {
        assert_eq!(
            admit(&[r(u64::MAX, 2)], u64::MAX),
            Err(Refusal::DoesNotFit(0))
        );
        assert_eq!(
            admit(&[r(1, u64::MAX)], u64::MAX),
            Err(Refusal::DoesNotFit(0))
        );
        assert_eq!(admit(&[r(0, 0)], 64), Err(Refusal::DoesNotFit(0)));
        assert_eq!(admit(&[r(33, 32)], 64), Err(Refusal::DoesNotFit(0)));
    }
}
