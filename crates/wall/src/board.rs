//! The only way to the hardware. A board does what it is asked and decides
//! nothing.

use crate::Refusal;
use plan::Name;
use region::Stretch;
use tables::Level;

/// How many bricks a board has memory for tables for: those that run, and as
/// many new ones.
pub const SETS: usize = 2 * plan::BRICKS;

/// How much memory the monitor looks at in one go. The library for digests stops
/// the program at 4 GB.
pub const PIECE: u64 = 0x1_0000;

/// What the monitor knows about itself and its machine, from its own measured
/// image and never from a place that a brick can write (`I-S11`).
#[derive(Clone, Copy, Debug)]
pub struct Identity {
    /// The name of this machine.
    pub machine: Name,
    /// The digest of this monitor.
    pub monitor: [u8; 32],
    /// The key that signs plans.
    pub key: [u8; 32],
}

/// What the TPM remembers without power (`I-S5`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Record {
    /// The number of the last accepted plan.
    pub number: u64,
    /// The digest of its signed part.
    pub digest: [u8; 32],
    /// The key that signed it.
    pub key: [u8; 32],
}

/// The hardware, as dull as possible.
pub trait Board {
    /// See [`Identity`].
    fn identity(&self) -> Identity;
    /// The memory that the firmware calls usable. The monitor's own may be in it.
    fn usable(&self) -> &[Stretch];
    /// All memory that the monitor uses itself, in one piece.
    fn own(&self) -> Stretch;
    /// How many cores there are, each with all its hyperthreads.
    fn cores(&self) -> u64;
    /// A boundary that the monitor needs and that is missing or off (`I-F3`).
    fn missing_boundary(&self) -> Option<&'static str>;

    /// Cuts every device off from all memory.
    fn cut_off_devices(&mut self);

    /// Writes zeros. Never for memory that a brick or a device can reach, and
    /// never outside usable memory.
    fn wipe(&mut self, memory: Stretch);
    /// Shows memory that no brick and no device can reach, at most [`PIECE`]
    /// bytes at a time.
    fn look(&mut self, memory: Stretch) -> &[u8];
    /// The memory for the tables of one brick, level 1 first. There are
    /// [`SETS`] of them, in the monitor's own memory.
    fn tables(&mut self, set: usize) -> [Level<'_>; 4];

    /// Copies the plan in one of the two stored places, and says how long it is.
    /// 0 when there is none, or when it is longer than `into`.
    fn stored(&mut self, place: usize, into: &mut [u8]) -> usize;
    /// The record in the TPM, if there is one.
    fn record(&mut self) -> Option<Record>;
    /// Replaces the record in one step, and says whether that worked.
    fn set_record(&mut self, record: &Record) -> bool;

    /// Takes these cores back, whatever they do. After that they use no tables
    /// and remember nothing of them.
    fn stop(&mut self, first_core: u64, cores: u64);
    /// Starts a brick on these cores, with its table of level 4 at `root`.
    fn run(&mut self, first_core: u64, cores: u64, root: u64);

    /// Tells the owner why a plan was refused.
    fn say(&mut self, refusal: &Refusal);
}
