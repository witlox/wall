//! Steps 3 to 5: whether a signed plan fits, whether memory holds what it names,
//! and the record that puts it in force.

use crate::changes::{Changes, changes};
use crate::kernel::plan_counts;
use crate::trust::Signed;
use crate::{Board, Bricks, PIECE, Record, Refusal, SETS};
use libcrux_sha2::{Digest, Sha256};
use plan::{BRICKS, Name, PARTITION, Plan};
use region::kernel::{region_fits, regions_disjoint};
use region::{Accepted, Stretch, admit};

/// A plan that fits, with tables for its new bricks. Only [`check`] makes it.
pub struct Checked<'a> {
    /// What ran when the plan was checked. Nobody else can change it until the
    /// plan is in force or refused (`I-F5`).
    old: &'a mut Bricks,
    plan: &'a Plan,
    record: Record,
    changes: Changes,
    /// For each brick its set of tables, and its table of level 4 if it is new.
    sets: [usize; BRICKS],
    roots: [u64; BRICKS],
}

/// A plan of which every program is in memory. Only [`Checked::programs`] makes it.
pub struct Complete<'a>(Checked<'a>);

/// A plan that is recorded. Only [`Complete::record`] makes it.
pub struct InForce<'a> {
    pub old: &'a mut Bricks,
    pub plan: &'a Plan,
    pub changes: Changes,
    pub sets: [usize; BRICKS],
    pub roots: [u64; BRICKS],
    /// Keeps other modules from making one.
    _seal: (),
}

/// Whether the plan is for this machine and this monitor, counts now, and gives
/// nothing twice. `again` allows the last accepted plan once more.
pub fn check<'a>(
    signed: &'a Signed,
    last: &Record,
    again: bool,
    old: &'a mut Bricks,
    board: &mut impl Board,
) -> Result<Checked<'a>, Refusal> {
    let (plan, own) = (&signed.plan, board.identity());
    if plan.mode != PARTITION {
        return Err(Refusal::Mode);
    }
    if plan.monitor != own.monitor {
        return Err(Refusal::Monitor);
    }
    if plan.machine != own.machine {
        return Err(Refusal::Machine);
    }
    let ours = last.key == own.key;
    let same = last.digest == signed.digest;
    if !plan_counts(plan.number, last.number, same, again, ours, signed.both) {
        return Err(if ours {
            Refusal::Number(last.number)
        } else {
            Refusal::OldKey
        });
    }
    if plan.control >= plan.bricks().len() as u64 {
        return Err(Refusal::Control);
    }
    bricks_apart(plan, board.cores())?;
    let accepted = memory(plan, board.usable(), board.own())?;
    let changes = changes(&old.plan, &old.up, plan);
    let mut checked = Checked {
        old,
        plan,
        record: Record {
            number: plan.number,
            digest: signed.digest,
            key: own.key,
        },
        changes,
        sets: [SETS; BRICKS],
        roots: [0; BRICKS],
    };
    checked.build(accepted, board)?;
    Ok(checked)
}

/// Each brick has a name of its own (`I-S19`) and cores of its own (`I-K1`,
/// `I-K3`).
fn bricks_apart(plan: &Plan, cores: u64) -> Result<(), Refusal> {
    for (i, a) in plan.bricks().iter().enumerate() {
        if !region_fits(a.first_core, a.cores, cores) {
            return Err(Refusal::Cores(a.name));
        }
        for b in &plan.bricks()[..i] {
            if a.name == b.name {
                return Err(Refusal::TwoNames(a.name));
            }
            if !regions_disjoint(b.first_core, b.cores, a.first_core, a.cores) {
                return Err(Refusal::SharedCore(b.name, a.name));
            }
        }
    }
    Ok(())
}

/// Asks [`admit`], and gives its answer with names. Every brick has some memory.
fn memory<'a>(plan: &'a Plan, usable: &[Stretch], own: Stretch) -> Result<Accepted<'a>, Refusal> {
    let owner = |i: usize| -> Name { plan.bricks()[plan.regions()[i].brick].name };
    for (i, brick) in plan.bricks().iter().enumerate() {
        if !plan.regions().iter().any(|region| region.brick == i) {
            return Err(Refusal::NoMemory(brick.name));
        }
    }
    admit(plan.regions(), usable, own).map_err(|refusal| match refusal {
        region::Refusal::BadOwn => Refusal::OwnMemory,
        region::Refusal::NotWhole(i) => Refusal::NotWhole(owner(i)),
        region::Refusal::NotUsable(i) => Refusal::Memory(owner(i)),
        region::Refusal::CoversOwn(i) => Refusal::OverMonitor(owner(i)),
        region::Refusal::Overlap(i, j) => Refusal::Overlap(owner(i), owner(j)),
        region::Refusal::Meet(i, _) => Refusal::Meet(owner(i)),
    })
}

impl<'a> Checked<'a> {
    /// Fills tables for each new brick, in sets that no running brick uses
    /// (`I-M5`). So nothing can go wrong with them once the plan is in force.
    fn build(&mut self, accepted: Accepted<'_>, board: &mut impl Board) -> Result<(), Refusal> {
        for (i, brick) in self.plan.bricks().iter().enumerate() {
            if let Some(before) = self.changes.stays[i] {
                self.sets[i] = self.old.sets[before];
            }
            if !self.changes.starts[i] {
                continue;
            }
            let old = &self.old;
            let used = |set: &usize| {
                let running = old
                    .up
                    .iter()
                    .zip(&old.sets)
                    .any(|(up, of)| *up && of == set);
                running || self.sets.contains(set)
            };
            let refusal = Refusal::Tables(brick.name);
            let set = (0..SETS).find(|set| !used(set)).ok_or(refusal)?;
            let root = tables::build(accepted, i, &mut board.tables(set));
            self.roots[i] = root.map_err(|_| refusal)?;
            self.sets[i] = set;
        }
        Ok(())
    }

    /// Whether the program of every new brick is where the plan says (`I-R4`).
    pub fn programs(self, board: &mut impl Board) -> Result<Complete<'a>, Refusal> {
        for (region, program) in self.plan.regions().iter().zip(self.plan.programs()) {
            if !self.changes.starts[region.brick] {
                continue;
            }
            if program.len > region.len || digest(region.base, program.len, board) != program.digest
            {
                return Err(Refusal::Program(self.plan.bricks()[region.brick].name));
            }
        }
        Ok(Complete(self))
    }
}

/// The digest of `len` bytes at `base`, taken piece by piece.
fn digest(base: u64, len: u64, board: &mut impl Board) -> [u8; 32] {
    let (mut hash, mut done, mut digest) = (Sha256::new(), 0, [0; 32]);
    while done < len {
        let piece = Stretch {
            base: base + done,
            len: PIECE.min(len - done),
        };
        hash.update(board.look(piece));
        done += piece.len;
    }
    hash.finish(&mut digest);
    digest
}

impl<'a> Complete<'a> {
    /// Writes the record in the TPM. That is the acceptance (`I-S5`).
    pub fn record(self, board: &mut impl Board) -> Result<InForce<'a>, Refusal> {
        let Self(checked) = self;
        if !board.set_record(&checked.record) {
            return Err(Refusal::RecordFailed);
        }
        Ok(InForce {
            old: checked.old,
            plan: checked.plan,
            changes: checked.changes,
            sets: checked.sets,
            roots: checked.roots,
            _seal: (),
        })
    }
}
