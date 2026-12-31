//! Whether memory can be given to a brick at all (`I-E4`, `I-E5`, `I-M7`): whole
//! pages, inside memory that the firmware calls usable, at addresses that page
//! tables can hold.
//!
//! Anneal proves the compiled body in place (`verification/page_kernel`).
//! [`crate::admit`] calls it.

/// The size of a page.
const PAGE: u64 = 0x1000;
/// Entries of page tables hold addresses below this, 2^52.
const REACH: u64 = 0x10_0000_0000_0000;
/// Four levels of page tables name addresses below this, 2^48.
const SEEN: u64 = 0x1_0000_0000_0000;

/// Whether the memory `[base, base + len)`, which the brick sees at `start`, is
/// made of whole pages, lies inside the usable stretch `[low, high)`, and can be
/// mapped. Written without sums, which could wrap.
#[must_use]
pub const fn range_usable(base: u64, len: u64, start: u64, low: u64, high: u64) -> bool {
    if len == 0
        || base & (PAGE - 1) != 0
        || len & (PAGE - 1) != 0
        || start & (PAGE - 1) != 0
        || base < low
        || high < len
        || SEEN < len
        || high - len < base
        || REACH - len < base
    {
        false
    } else {
        start <= SEEN - len
    }
}
