//! The hardware that follows page tables.

/// Who walks the tables.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Walker {
    /// Bit 7 says whether an entry is a page (APM volume 2, 5.3 and 15.25).
    Core,
    /// Bits 9 to 11 say it (IOMMU specification 1.20, 2.2.3 and 3.2.4).
    Device,
}

/// Memory that a walk reaches.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Page {
    /// First address as the brick sees it.
    pub guest: u64,
    /// Length in bytes.
    pub size: u64,
    /// First address in the machine.
    pub place: u64,
    /// Whether the brick can read it.
    pub read: bool,
    /// Whether the brick can write it.
    pub write: bool,
    /// Whether the brick can run code from it. Always true for a device.
    pub run: bool,
}

/// Follows every word in the tables, for all addresses that four levels can
/// name. Returns the memory it reaches and how many words it used. `word_at` knows the
/// words of tables only.
///
/// # Panics
/// When the walk reads memory that is not a table, because then the brick
/// decides where it leads, and at each word that the hardware refuses.
#[must_use]
pub fn walk(word_at: impl Fn(u64) -> Option<u64>, root: u64, walker: Walker) -> (Vec<Page>, usize) {
    let mut pages = Vec::new();
    let mut used = 0;
    let mut open = vec![(root, 4, 0, [true; 3])];
    while let Some((table, level, first, rights)) = open.pop() {
        let size = 1 << (12 + 9 * (level - 1));
        for slot in 0..512 {
            let word = word_at(table + 8 * slot);
            let word = word.unwrap_or_else(|| panic!("the walk left the tables at {table:#x}"));
            let bit = |n: u32| word >> n & 1 == 1;
            used += usize::from(word != 0);
            if !bit(0) {
                continue;
            }
            let place = word & 0x000F_FFFF_FFFF_F000;
            let next = word >> 9 & 7;
            let (is_page, [read, write, run]) = match walker {
                // A core walks these tables as user code does, so bit 2 decides all.
                Walker::Core => {
                    assert!(level < 4 || !bit(7), "bit 7 is reserved on level 4");
                    assert!(!bit(3) && !bit(4), "not the usual kind of memory");
                    assert!(level > 1 || !bit(7), "not the usual kind of memory");
                    let page = level == 1 || bit(7);
                    (page, [bit(2), bit(2) && bit(1), bit(2) && !bit(63)])
                }
                Walker::Device => {
                    assert!(next < level, "an IOMMU refuses this level");
                    let reserved = if next == 0 { 52..=58 } else { 52..=60 };
                    assert!(
                        !reserved.into_iter().any(bit),
                        "an IOMMU refuses these bits"
                    );
                    (next == 0, [bit(61), bit(62), true])
                }
            };
            let rights = [read && rights[0], write && rights[1], run && rights[2]];
            let guest = first + slot * size;
            if is_page {
                assert_eq!(place % size, 0, "a page that is not aligned");
                let [read, write, run] = rights;
                pages.push(Page {
                    guest,
                    size,
                    place,
                    read,
                    write,
                    run,
                });
            } else {
                let below = if walker == Walker::Core {
                    level - 1
                } else {
                    next
                };
                open.push((place, below, guest, rights));
            }
        }
    }
    (pages, used)
}
