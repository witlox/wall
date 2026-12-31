//! For tests only: page tables in ordinary memory, and the hardware that walks
//! them, written from AMD's manuals and not from the code under test.

use region::Accepted;
use std::collections::HashMap;
use std::hash::BuildHasher;
use tables::{Level, Refusal, Table, build};

/// Where the tables of each level pretend to be in the machine.
pub const AT: [u64; 4] = [0x10_0000, 0x20_0000, 0x30_0000, 0x40_0000];

/// Memory for the tables of one brick, 32 for each level.
#[derive(Debug)]
pub struct Tables {
    /// `memory[0]` is level 1.
    pub memory: [Vec<Table>; 4],
}

/// Who walks the tables.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Walker {
    /// Bit 7 says whether an entry is a page (APM volume 2, 5.3 and 15.25).
    Core,
    /// Bits 9 to 11 say it (IOMMU specification 1.20, 2.2.3 and 3.2.4).
    Device,
}

impl Default for Tables {
    fn default() -> Self {
        Self::full_of(0)
    }
}

impl Tables {
    /// Memory in which every word is `word`.
    #[must_use]
    pub fn full_of(word: u64) -> Self {
        Self {
            memory: std::array::from_fn(|_| vec![[word; 512]; 32]),
        }
    }

    /// Runs [`build`] on this memory, for the first brick of the plan.
    ///
    /// # Errors
    /// What [`build`] refuses.
    pub fn build(&mut self, accepted: Accepted<'_>) -> Result<u64, Refusal> {
        let mut at = AT.into_iter();
        let mut levels = self.memory.each_mut().map(|tables| Level {
            at: at.next().unwrap_or_default(),
            tables,
        });
        build(accepted, 0, &mut levels)
    }

    /// Every word, by its address in the machine.
    #[must_use]
    pub fn words(&self) -> HashMap<u64, u64> {
        let mut words = HashMap::new();
        for (at, tables) in AT.iter().zip(&self.memory) {
            for (address, word) in (*at..).step_by(8).zip(tables.as_flattened()) {
                words.insert(address, *word);
            }
        }
        words
    }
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
/// name. Returns the memory it reaches and how many words it used.
///
/// # Panics
/// When the walk reads memory that is not a table, because then the brick
/// decides where it leads, and at each word that the hardware refuses.
#[must_use]
pub fn walk<S: BuildHasher>(
    words: &HashMap<u64, u64, S>,
    root: u64,
    walker: Walker,
) -> (Vec<Page>, usize) {
    let mut pages = Vec::new();
    let mut used = 0;
    let mut open = vec![(root, 4, 0, [true; 3])];
    while let Some((table, level, first, rights)) = open.pop() {
        let size = 1 << (12 + 9 * (level - 1));
        for slot in 0..512 {
            let word = words.get(&(table + 8 * slot));
            let word = *word.unwrap_or_else(|| panic!("the walk left the tables at {table:#x}"));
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
