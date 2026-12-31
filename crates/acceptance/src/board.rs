//! A machine in ordinary memory. It stops the test at some mistakes that a real one
//! would punish later: a look at memory that somebody still uses or a wipe of it, a
//! wipe or a start before the record is written, tables that are in use, and tables
//! outside the monitor's memory.

use crate::{Page, Walker, walk};
use libcrux_sha2::sha256;
use plan::{LONGEST, SIGNED};
use region::Stretch;
use std::collections::BTreeMap;
use tables::{Level, Table};
use wall::{Board, Identity, PIECE, Record, Refusal, SETS};

/// Where the memory for tables starts, inside the monitor's own.
pub const TABLES_AT: u64 = 0x10_0000;
/// How many tables a set has on each level.
const TABLES: usize = 8;
const PAGE: u64 = 4096;

/// A brick on its cores.
#[derive(Clone, Debug)]
pub struct Running {
    /// The first of its cores.
    pub first_core: u64,
    /// How many it has.
    pub cores: u64,
    /// Its table of level 4.
    pub root: u64,
    /// What it reached when it started.
    pub pages: Vec<Page>,
}

/// The machine.
#[derive(Debug)]
pub struct TestBoard {
    /// What the monitor was built with.
    pub identity: Identity,
    /// What the firmware calls usable.
    pub usable: Vec<Stretch>,
    /// The monitor's memory.
    pub own: Stretch,
    /// How many cores there are.
    pub cores: u64,
    /// A boundary that is off.
    pub missing: Option<&'static str>,
    /// The two stored plans. Bricks can write here.
    pub places: [Vec<u8>; 2],
    /// Other things on the disk. Bricks can write here, and nothing reads it.
    pub disk: BTreeMap<String, String>,
    /// What the TPM holds.
    pub record: Option<Record>,
    /// How many times the TPM will fail while it takes a new record.
    pub tpm_fails: usize,
    /// A byte that no program contains. When the first brick starts, it may be
    /// nowhere in the memory for bricks.
    pub pattern: Option<u8>,
    /// Whether a wipe does anything, to see that a test notices it.
    pub wipe_works: bool,
    /// The bricks that run.
    pub running: Vec<Running>,
    /// Why something was refused.
    pub said: Vec<String>,
    /// How often the record was written since the machine started.
    pub recorded: usize,
    devices_on: bool,
    pages: BTreeMap<u64, Vec<u8>>,
    tables: Vec<[Vec<Table>; 4]>,
    shown: Vec<u8>,
}

fn meets(a: u64, a_len: u64, b: u64, b_len: u64) -> bool {
    u128::from(a) < u128::from(b) + u128::from(b_len)
        && u128::from(b) < u128::from(a) + u128::from(a_len)
}

impl TestBoard {
    /// A machine with 1 GB of memory and 8 cores. The first 16 MB are the
    /// monitor's, and its memory for tables is full of old entries.
    #[must_use]
    pub fn new(identity: Identity) -> Self {
        // A 2 MB page, present, open and writable, for cores and devices.
        let old = 0x300_0000 | 0x7000_0000_0000_00E7;
        Self {
            identity,
            usable: vec![Stretch {
                base: 0,
                len: 0x4000_0000,
            }],
            own: Stretch {
                base: 0,
                len: 0x100_0000,
            },
            cores: 8,
            missing: None,
            places: [Vec::new(), Vec::new()],
            disk: BTreeMap::new(),
            record: None,
            tpm_fails: 0,
            pattern: None,
            wipe_works: true,
            running: Vec::new(),
            said: Vec::new(),
            recorded: 0,
            devices_on: true,
            pages: BTreeMap::new(),
            tables: (0..SETS)
                .map(|_| std::array::from_fn(|_| vec![[old; 512]; TABLES]))
                .collect(),
            shown: Vec::new(),
        }
    }

    /// Writes into memory from outside, as the boot loader does or an earlier
    /// system did.
    ///
    /// # Panics
    /// Never.
    pub fn put(&mut self, at: u64, bytes: &[u8]) {
        for (at, byte) in (at..).zip(bytes) {
            let page = self.pages.entry(at / PAGE).or_insert_with(|| vec![0; 4096]);
            page[usize::try_from(at % PAGE).expect("small")] = *byte;
        }
    }

    /// Every byte in this memory that is not 0, with its address.
    #[must_use]
    pub fn not_empty(&self, base: u64, len: u64) -> Vec<(u64, u8)> {
        let pages = self.pages.range(base / PAGE..=(base + len) / PAGE);
        pages
            .flat_map(|(page, bytes)| (page * PAGE..).zip(bytes.iter().copied()))
            .filter(|(at, byte)| *byte != 0 && (base..base + len).contains(at))
            .collect()
    }

    /// The address of the first table of this level in a set.
    #[must_use]
    pub fn table_at(set: usize, level: usize) -> u64 {
        TABLES_AT + ((set * 4 + level - 1) * TABLES) as u64 * PAGE
    }

    /// The word at this address, if it is in memory for tables.
    #[must_use]
    pub fn word(&self, at: u64) -> Option<u64> {
        let word = usize::try_from(at.checked_sub(TABLES_AT)? / 8).ok()?;
        let (table, slot) = (word / 512, word % 512);
        let levels = self.tables.get(table / TABLES / 4)?;
        Some(levels[table / TABLES % 4][table % TABLES][slot])
    }

    /// All words of the set in which this table is, level 1 first.
    ///
    /// # Panics
    /// When this is not a table.
    #[must_use]
    pub fn set_of(&self, root: u64) -> [&[u64]; 4] {
        let table = usize::try_from((root - TABLES_AT) / PAGE).expect("small");
        self.tables[table / TABLES / 4]
            .each_ref()
            .map(|level| level.as_flattened())
    }

    /// The record that the TPM would hold after this plan.
    #[must_use]
    pub fn record_of(number: u64, signed: &[u8], key: [u8; 32]) -> Record {
        Record {
            number,
            digest: sha256(&signed[SIGNED..]),
            key,
        }
    }

    /// The machine loses its power. Disk and TPM stay.
    pub fn power_cut(&mut self) {
        self.running.clear();
        self.said.clear();
        self.recorded = 0;
        self.devices_on = true;
    }

    /// Stops the test when somebody else can use this memory.
    fn alone(&self, what: &str, memory: Stretch) {
        let Stretch { base, len } = memory;
        assert!(!self.devices_on, "{what} while devices reach all memory");
        let meets_own = meets(base, len, self.own.base, self.own.len);
        assert!(!meets_own, "{what} of the monitor's memory: {memory:x?}");
        let inside = |u: &Stretch| u.base <= base && base + len <= u.base + u.len;
        let usable = self.usable.iter().any(inside);
        assert!(usable, "{what} outside usable memory: {memory:x?}");
        for page in self.running.iter().flat_map(|brick| &brick.pages) {
            let meets = meets(base, len, page.place, page.size);
            assert!(!meets, "{what} of memory in use: {memory:x?}");
        }
    }
}

impl Board for TestBoard {
    fn identity(&self) -> Identity {
        self.identity
    }

    fn usable(&self) -> &[Stretch] {
        &self.usable
    }

    fn own(&self) -> Stretch {
        self.own
    }

    fn cores(&self) -> u64 {
        self.cores
    }

    fn missing_boundary(&self) -> Option<&'static str> {
        self.missing
    }

    fn cut_off_devices(&mut self) {
        self.devices_on = false;
    }

    fn wipe(&mut self, memory: Stretch) {
        self.alone("a wipe", memory);
        assert!(memory.len > 0, "a wipe of nothing");
        assert!(self.recorded > 0, "a wipe before the plan is recorded");
        if self.wipe_works {
            for (at, _) in self.not_empty(memory.base, memory.len) {
                self.put(at, &[0]);
            }
        }
    }

    fn look(&mut self, memory: Stretch) -> &[u8] {
        self.alone("a look", memory);
        assert!((1..=PIECE).contains(&memory.len), "too much at once");
        let len = usize::try_from(memory.len).expect("small in a test");
        self.shown = vec![0; len];
        for (at, byte) in self.not_empty(memory.base, memory.len) {
            self.shown[usize::try_from(at - memory.base).expect("small")] = byte;
        }
        &self.shown
    }

    fn tables(&mut self, set: usize) -> [Level<'_>; 4] {
        let root = Self::table_at(set, 4);
        let used = self.running.iter().any(|brick| brick.root == root);
        assert!(!used, "a running brick uses these tables");
        let mut level = 0;
        self.tables[set].each_mut().map(|tables| {
            level += 1;
            Level {
                at: Self::table_at(set, level),
                tables,
            }
        })
    }

    fn stored(&mut self, place: usize, into: &mut [u8]) -> usize {
        assert_eq!(into.len(), LONGEST);
        let bytes = &self.places[place];
        if bytes.len() > into.len() {
            return 0;
        }
        into[..bytes.len()].copy_from_slice(bytes);
        bytes.len()
    }

    fn record(&mut self) -> Option<Record> {
        self.record
    }

    fn set_record(&mut self, record: &Record) -> bool {
        if self.tpm_fails > 0 {
            self.tpm_fails -= 1;
            return false;
        }
        self.record = Some(*record);
        self.recorded += 1;
        true
    }

    fn stop(&mut self, first_core: u64, cores: u64) {
        let of = |b: &Running| (b.first_core, b.cores) == (first_core, cores);
        let at = self.running.iter().position(of);
        self.running
            .remove(at.expect("only a running brick is stopped"));
    }

    fn run(&mut self, first_core: u64, cores: u64, root: u64) {
        assert!(!self.devices_on, "a start while devices reach all memory");
        assert!(self.recorded > 0, "a start before the plan is recorded");
        assert!(
            cores > 0 && first_core + cores <= self.cores,
            "no such core"
        );
        for brick in &self.running {
            let meets = meets(first_core, cores, brick.first_core, brick.cores);
            assert!(!meets, "a core that runs another brick");
        }
        if let (true, Some(pattern), true) =
            (self.running.is_empty(), self.pattern, self.wipe_works)
        {
            for u in &self.usable {
                let left = self.not_empty(u.base, u.len);
                let clean = left.iter().all(|(_, byte)| *byte != pattern);
                assert!(clean, "a start before all memory is wiped");
            }
        }
        let (pages, _) = walk(|at| self.word(at), root, Walker::Core);
        for page in &pages {
            // Nobody else uses what this brick will reach.
            self.alone(
                "a start",
                Stretch {
                    base: page.place,
                    len: page.size,
                },
            );
        }
        self.running.push(Running {
            first_core,
            cores,
            root,
            pages,
        });
    }

    fn say(&mut self, refusal: &Refusal) {
        self.said.push(refusal.to_string());
    }
}
