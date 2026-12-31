//! Why nothing starts, in words for the owner.

use core::fmt;
use plan::Name;

/// Why a plan or a machine is refused.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Refusal {
    /// `I-F3`.
    Boundary(&'static str),
    /// `I-S5`.
    NoRecord,
    /// `I-S5`: whether the record was written is not known.
    RecordFailed,
    /// `I-S3`.
    NoPlan,
    /// `I-S11`: the owner has not set the plan key, or anybody can sign with it.
    Key,
    /// `I-S1`.
    Signature,
    /// It is signed, but it is not a plan.
    Layout,
    /// `I-S13`.
    Mode,
    /// `I-S13`.
    Monitor,
    /// `I-S7`.
    Machine,
    /// `I-S4`: the number of the last accepted plan.
    Number(u64),
    /// `I-S17`.
    OldKey,
    /// `I-S7`.
    Control,
    /// `I-S19`.
    TwoNames(Name),
    /// `I-E4`.
    NotWhole(Name),
    /// `I-E1`, `I-E5`.
    Memory(Name),
    /// `I-S7`: a brick without memory cannot start.
    NoMemory(Name),
    /// `I-M3`.
    OverMonitor(Name),
    /// `I-M2`.
    Overlap(Name, Name),
    /// `I-M7`.
    Meet(Name),
    /// `I-K3`: a brick has no cores, or more than there are.
    Cores(Name),
    /// `I-K1`.
    SharedCore(Name, Name),
    /// `I-M7`: its memory is in too many pieces for the monitor's tables.
    Tables(Name),
    /// The board describes the monitor's memory in a way that makes no sense.
    OwnMemory,
    /// `I-R4`.
    Program(Name),
}

impl fmt::Display for Refusal {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Boundary(name) => write!(f, "{name} is missing or off"),
            Self::NoRecord => f.write_str("the TPM has no record of the last plan"),
            Self::RecordFailed => f.write_str("the TPM did not take the record"),
            Self::NoPlan => f.write_str("there is no plan"),
            Self::Key => f.write_str("this monitor has no usable plan key"),
            Self::Signature => f.write_str("the signature is not valid"),
            Self::Layout => f.write_str("the plan cannot be read"),
            Self::Mode => f.write_str("the mode is not partition"),
            Self::Monitor => f.write_str("it names another monitor"),
            Self::Machine => f.write_str("it is for another machine"),
            Self::Number(last) => write!(f, "it is not newer than plan {last}"),
            Self::OldKey => f.write_str("the old plan key has not signed it"),
            Self::Control => f.write_str("it starts no control brick"),
            Self::TwoNames(a) => write!(f, "the name \"{a}\" is there twice"),
            Self::NotWhole(a) => write!(f, "memory of \"{a}\" is not made of whole pages"),
            Self::Memory(a) => write!(f, "memory of \"{a}\" is not usable memory"),
            Self::NoMemory(a) => write!(f, "\"{a}\" has no memory"),
            Self::OverMonitor(a) => write!(f, "memory of \"{a}\" belongs to the monitor"),
            Self::Overlap(a, b) => write!(f, "memory of \"{a}\" and \"{b}\" overlaps"),
            Self::Meet(a) => write!(f, "\"{a}\" sees two parts of its memory at one address"),
            Self::Cores(a) => write!(f, "the cores of \"{a}\" do not exist"),
            Self::SharedCore(a, b) => write!(f, "\"{a}\" and \"{b}\" share a core"),
            Self::Tables(a) => write!(f, "there are too few tables for the memory of \"{a}\""),
            Self::OwnMemory => f.write_str("the monitor does not know its own memory"),
            Self::Program(a) => write!(f, "the program of \"{a}\" is not what the plan names"),
        }
    }
}
