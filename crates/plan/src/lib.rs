//! The fixed layout of a plan. Whoever calls [`read`] has checked the signature
//! before (`I-S1`).
//!
//! ```text
//! signature with the plan key                      64 bytes
//! signature with the key before it, or zeros       64
//! "wallpln1"                                        8   from here on it is signed
//! mode, number                                      8 each
//! name of the machine, digest of the monitor       32 each
//! position of the control brick                     8
//! how many bricks, how many ranges                  8 each
//! each brick: name                                 32
//!             first core, how many cores            8 each
//! each range: position of its brick                 8
//!             place, length, place for the brick    8 each
//!             length of the program at its start    8
//!             digest of that program (SHA-256)     32
//! ```
//!
//! Numbers have their lowest byte first. Nothing follows the last range.
#![no_std]
#![forbid(unsafe_code)]

use core::fmt;
use region::Region;

/// The most bricks that a plan can have.
pub const BRICKS: usize = 32;
/// The most ranges of memory that a plan can have.
pub const RANGES: usize = 256;
/// Where the signed part starts.
pub const SIGNED: usize = 128;
/// The longest plan.
pub const LONGEST: usize = SIGNED + 112 + BRICKS * 48 + RANGES * 72;
/// The mode of a plan for the monitor. Process mode is 2.
pub const PARTITION: u64 = 1;

const MARK: [u8; 8] = *b"wallpln1";

/// A name of 1 to 32 visible ASCII characters, with zeros behind it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Name([u8; 32]);

impl Name {
    /// Refuses everything that could look like another name.
    #[must_use]
    pub fn new(bytes: [u8; 32]) -> Option<Self> {
        let len = bytes.iter().position(|b| *b == 0).unwrap_or(32);
        let (name, rest) = bytes.split_at(len);
        let good = len > 0 && name.iter().all(u8::is_ascii_graphic) && rest.iter().all(|b| *b == 0);
        good.then_some(Self(bytes))
    }
}

impl fmt::Display for Name {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let len = self.0.iter().position(|b| *b == 0).unwrap_or(32);
        f.write_str(core::str::from_utf8(&self.0[..len]).unwrap_or("?"))
    }
}

/// One brick.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Brick {
    /// Its name.
    pub name: Name,
    /// Its first core. A number stands for a core with all its hyperthreads.
    pub first_core: u64,
    /// How many cores it has.
    pub cores: u64,
}

/// What is at the start of a range. The rest of the range is empty.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Program {
    /// Length in bytes, 0 if there is none.
    pub len: u64,
    /// SHA-256 of these bytes.
    pub digest: [u8; 32],
}

/// A plan, as it was written. Whether it makes sense is for others to check.
#[derive(Clone, Debug)]
pub struct Plan {
    /// Partition or process mode.
    pub mode: u64,
    /// A plan replaces those with a lower number.
    pub number: u64,
    /// The machine it is for.
    pub machine: Name,
    /// Digest of the monitor it is for.
    pub monitor: [u8; 32],
    /// Position of the control brick.
    pub control: u64,
    bricks: [Brick; BRICKS],
    brick_count: usize,
    regions: [Region; RANGES],
    programs: [Program; RANGES],
    range_count: usize,
}

impl Plan {
    /// A plan without bricks.
    #[must_use]
    pub const fn new() -> Self {
        let nobody = Name(*b"nobody\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0");
        let brick = Brick {
            name: nobody,
            first_core: 0,
            cores: 0,
        };
        let region = Region {
            brick: 0,
            base: 0,
            len: 0,
            start: 0,
        };
        let program = Program {
            len: 0,
            digest: [0; 32],
        };
        Self {
            mode: PARTITION,
            number: 0,
            machine: nobody,
            monitor: [0; 32],
            control: 0,
            bricks: [brick; BRICKS],
            brick_count: 0,
            regions: [region; RANGES],
            programs: [program; RANGES],
            range_count: 0,
        }
    }

    /// The bricks.
    #[must_use]
    pub fn bricks(&self) -> &[Brick] {
        &self.bricks[..self.brick_count]
    }

    /// The memory of all bricks.
    #[must_use]
    pub fn regions(&self) -> &[Region] {
        &self.regions[..self.range_count]
    }

    /// The program at the start of each region.
    #[must_use]
    pub fn programs(&self) -> &[Program] {
        &self.programs[..self.range_count]
    }

    /// Adds a brick. `None` when there is no room.
    pub fn add_brick(&mut self, brick: Brick) -> Option<()> {
        *self.bricks.get_mut(self.brick_count)? = brick;
        self.brick_count += 1;
        Some(())
    }

    /// Adds memory to a brick. `None` when there is no room or no such brick.
    pub fn add_range(&mut self, region: Region, program: Program) -> Option<()> {
        self.bricks().get(region.brick)?;
        *self.regions.get_mut(self.range_count)? = region;
        self.programs[self.range_count] = program;
        self.range_count += 1;
        Some(())
    }

    /// Whether the brick `mine` is exactly the brick `theirs` of the other plan.
    #[must_use]
    pub fn same_brick(&self, mine: usize, other: &Self, theirs: usize) -> bool {
        self.bricks().get(mine).is_some()
            && self.bricks().get(mine) == other.bricks().get(theirs)
            && self.ranges_of(mine).eq(other.ranges_of(theirs))
    }

    fn ranges_of(&self, brick: usize) -> impl Iterator<Item = (u64, u64, u64, &Program)> {
        let all = self.regions().iter().zip(self.programs());
        all.filter(move |(r, _)| r.brick == brick)
            .map(|(r, program)| (r.base, r.len, r.start, program))
    }
}

impl Default for Plan {
    fn default() -> Self {
        Self::new()
    }
}

/// Takes fixed pieces from the front.
struct Reader<'a>(&'a [u8]);

impl Reader<'_> {
    fn bytes<const N: usize>(&mut self) -> Option<[u8; N]> {
        let (piece, rest) = self.0.split_first_chunk()?;
        self.0 = rest;
        Some(*piece)
    }

    fn number(&mut self) -> Option<u64> {
        self.bytes().map(u64::from_le_bytes)
    }
}

/// The number in the signed part, before anybody has checked it. Good only for
/// deciding which of two plans to look at first.
#[must_use]
pub fn claimed_number(signed: &[u8]) -> u64 {
    let number = signed.get(16..24).and_then(|piece| piece.try_into().ok());
    number.map_or(0, u64::from_le_bytes)
}

/// Reads the signed part of a plan. `None` when it does not have exactly the
/// layout above.
#[must_use]
pub fn read(signed: &[u8]) -> Option<Plan> {
    let mut from = Reader(signed);
    let mut plan = Plan::new();
    if from.bytes()? != MARK {
        return None;
    }
    plan.mode = from.number()?;
    plan.number = from.number()?;
    plan.machine = Name::new(from.bytes()?)?;
    plan.monitor = from.bytes()?;
    plan.control = from.number()?;
    let (bricks, ranges) = (from.number()?, from.number()?);
    for _ in 0..bricks {
        plan.add_brick(Brick {
            name: Name::new(from.bytes()?)?,
            first_core: from.number()?,
            cores: from.number()?,
        })?;
    }
    for _ in 0..ranges {
        let region = Region {
            brick: usize::try_from(from.number()?).ok()?,
            base: from.number()?,
            len: from.number()?,
            start: from.number()?,
        };
        let program = Program {
            len: from.number()?,
            digest: from.bytes()?,
        };
        plan.add_range(region, program)?;
    }
    from.0.is_empty().then_some(plan)
}

/// Writes a plan without its signatures, which go in front of [`SIGNED`], and
/// returns its length. `None` when `into` is too short.
pub fn write(plan: &Plan, into: &mut [u8]) -> Option<usize> {
    let mut at = 0;
    let mut put = |bytes: &[u8]| {
        into.get_mut(at..at + bytes.len())?.copy_from_slice(bytes);
        at += bytes.len();
        Some(())
    };
    put(&[0; SIGNED])?;
    put(&MARK)?;
    put(&plan.mode.to_le_bytes())?;
    put(&plan.number.to_le_bytes())?;
    put(&plan.machine.0)?;
    put(&plan.monitor)?;
    put(&plan.control.to_le_bytes())?;
    put(&(plan.brick_count as u64).to_le_bytes())?;
    put(&(plan.range_count as u64).to_le_bytes())?;
    for brick in plan.bricks() {
        put(&brick.name.0)?;
        put(&brick.first_core.to_le_bytes())?;
        put(&brick.cores.to_le_bytes())?;
    }
    for (region, program) in plan.regions().iter().zip(plan.programs()) {
        for number in [
            region.brick as u64,
            region.base,
            region.len,
            region.start,
            program.len,
        ] {
            put(&number.to_le_bytes())?;
        }
        put(&program.digest)?;
    }
    Some(at)
}

#[cfg(test)]
mod tests {
    #![allow(clippy::large_stack_arrays)] // 20 KB, in a test
    use super::*;

    fn name(text: &str) -> Name {
        let mut bytes = [0; 32];
        bytes[..text.len()].copy_from_slice(text.as_bytes());
        Name::new(bytes).expect("a good name")
    }

    fn brick(text: &str) -> Brick {
        Brick {
            name: name(text),
            first_core: 1,
            cores: 2,
        }
    }

    const REGION: Region = Region {
        brick: 1,
        base: 0x1000,
        len: 0x2000,
        start: 0x3000,
    };
    const PROGRAM: Program = Program {
        len: 0x10,
        digest: [7; 32],
    };

    /// Two bricks with one range each.
    fn plan() -> Plan {
        let mut plan = Plan::new();
        plan.number = 0x0102;
        plan.machine = name("box-1");
        plan.monitor = [9; 32];
        plan.control = 1;
        plan.add_brick(brick("agent")).expect("room");
        plan.add_brick(brick("control")).expect("room");
        plan.add_range(REGION, PROGRAM).expect("room");
        let other = Region { brick: 0, ..REGION };
        plan.add_range(other, PROGRAM).expect("room");
        plan
    }

    /// The signed part, and where it ends.
    fn bytes(plan: &Plan) -> ([u8; LONGEST], usize) {
        let mut all = [0xAA; LONGEST];
        let end = write(plan, &mut all).expect("room");
        (all, end)
    }

    #[test]
    fn every_field_is_at_its_place() {
        let (all, end) = bytes(&plan());
        let number = |at: usize| u64::from_le_bytes(all[at..at + 8].try_into().expect("8 bytes"));
        assert_eq!(end, 128 + 112 + 2 * 48 + 2 * 72);
        assert_eq!(all[..128], [0; 128]);
        assert_eq!(all[128..136], *b"wallpln1");
        assert_eq!([number(136), number(144)], [1, 0x0102]);
        assert_eq!((all[144], all[145]), (2, 1));
        assert_eq!(all[152..158], *b"box-1\0");
        assert_eq!(all[184..216], [9; 32]);
        assert_eq!([number(216), number(224), number(232)], [1, 2, 2]);
        assert_eq!(all[240..246], *b"agent\0");
        assert_eq!([number(272), number(280)], [1, 2]);
        assert_eq!(all[288..296], *b"control\0");
        let first = [336, 344, 352, 360, 368].map(number);
        assert_eq!(first, [1, 0x1000, 0x2000, 0x3000, 0x10]);
        assert_eq!(all[376..408], [7; 32]);
        assert_eq!(number(408), 0);
    }

    #[test]
    fn what_is_read_is_what_was_written() {
        let (all, end) = bytes(&plan());
        let back = read(&all[SIGNED..end]).expect("a good plan");
        assert_eq!(bytes(&back), (all, end));
        assert_eq!((back.bricks().len(), back.regions()[0]), (2, REGION));
        assert_eq!(back.programs(), [PROGRAM; 2]);
        assert_eq!(claimed_number(&all[SIGNED..end]), 0x0102);
        assert_eq!(claimed_number(&all[SIGNED..SIGNED + 23]), 0);
    }

    #[test]
    fn no_other_length_is_a_plan() {
        let (all, end) = bytes(&plan());
        for wrong in (SIGNED..end).chain([end + 1, end + 72]) {
            assert!(read(&all[SIGNED..wrong]).is_none(), "{wrong}");
        }
    }

    #[test]
    fn counts_that_are_too_high_are_refused() {
        for (at, most) in [(224, BRICKS), (232, RANGES)] {
            for count in [most as u64 + 1, u64::MAX] {
                let (mut all, _) = bytes(&plan());
                all[at..at + 8].copy_from_slice(&count.to_le_bytes());
                // Enough good bricks or ranges to reach the limit.
                for i in 2..=most {
                    let (from, len) = if at == 224 { (240, 48) } else { (336, 72) };
                    let to = from + i * len;
                    if to + len <= LONGEST {
                        all.copy_within(from..from + len, to);
                    }
                }
                assert!(read(&all[SIGNED..]).is_none(), "{at} {count}");
            }
        }
    }

    #[test]
    fn a_full_plan_fits_and_one_more_does_not() {
        let mut full = Plan::new();
        for _ in 0..BRICKS {
            full.add_brick(brick("same")).expect("room");
        }
        for _ in 0..RANGES {
            full.add_range(REGION, PROGRAM).expect("room");
        }
        assert!(full.add_brick(brick("more")).is_none());
        assert!(full.add_range(REGION, PROGRAM).is_none());
        let (all, end) = bytes(&full);
        assert_eq!(end, LONGEST);
        assert!(read(&all[SIGNED..]).is_some());
        assert!(write(&full, &mut [0; LONGEST - 1]).is_none());
    }

    #[test]
    fn a_range_of_a_brick_that_is_not_there_is_refused() {
        for wrong in [2, u64::MAX] {
            let (mut all, end) = bytes(&plan());
            all[336..344].copy_from_slice(&wrong.to_le_bytes());
            assert!(read(&all[SIGNED..end]).is_none());
        }
    }

    #[test]
    fn a_name_has_one_form_only() {
        for bad in [
            &b""[..],
            b"\0agent",
            b"agent\0x",
            b"a gent",
            b"a\ngent",
            b"\xC3\xA9",
        ] {
            let mut bytes = [0; 32];
            bytes[..bad.len()].copy_from_slice(bad);
            assert_eq!(Name::new(bytes), None, "{bad:?}");
        }
        assert!(Name::new([b'a'; 32]).is_some());
    }

    #[test]
    fn another_layout_is_refused() {
        let (mut all, end) = bytes(&plan());
        all[135] = b'2';
        assert!(read(&all[SIGNED..end]).is_none());
    }

    #[test]
    fn one_difference_makes_another_brick() {
        let old = plan();
        assert!(old.same_brick(1, &plan(), 1));
        assert!(!old.same_brick(0, &plan(), 1));
        assert!(!old.same_brick(2, &plan(), 2));
        let region = |change: fn(&mut Region)| {
            let mut new = plan();
            change(&mut new.regions[0]);
            old.same_brick(1, &new, 1)
        };
        assert!(!region(|r| r.base += 1));
        assert!(!region(|r| r.len += 1));
        assert!(!region(|r| r.start += 1));
        assert!(!region(|r| r.brick = 0));
        let mut new = plan();
        new.programs[0].digest[31] = 0;
        assert!(!old.same_brick(1, &new, 1));
        new = plan();
        new.programs[0].len += 1;
        assert!(!old.same_brick(1, &new, 1));
        new = plan();
        new.bricks[1].cores += 1;
        assert!(!old.same_brick(1, &new, 1));
        // Another control brick, or a change elsewhere, leaves this one as it is.
        new = plan();
        new.control = 0;
        new.programs[1].len += 1;
        assert!(old.same_brick(1, &new, 1));
    }
}
