//! A plan that a test is still writing, with the programs it names.

use libcrux_ed25519::{secret_to_public, sign};
use libcrux_sha2::sha256;
use plan::{Brick, LONGEST, Name, Plan, Program, SIGNED, write};
use region::Region;

/// Memory of a brick, with the program at its start.
#[derive(Clone, Debug)]
pub struct DraftRange {
    /// First address in the machine.
    pub base: u64,
    /// Length in bytes.
    pub len: u64,
    /// First address as the brick sees it.
    pub start: u64,
    /// What the plan says is there.
    pub program: Vec<u8>,
}

/// One brick.
#[derive(Clone, Debug)]
pub struct DraftBrick {
    /// Its name.
    pub name: String,
    /// Its first core.
    pub first_core: u64,
    /// How many cores it has.
    pub cores: u64,
    /// Its memory.
    pub ranges: Vec<DraftRange>,
}

/// A plan before it is signed.
#[derive(Clone, Debug)]
pub struct Draft {
    /// Its number.
    pub number: u64,
    /// Its mode.
    pub mode: u64,
    /// The machine it is for.
    pub machine: String,
    /// The monitor it is for.
    pub monitor: [u8; 32],
    /// Position of the control brick.
    pub control: u64,
    /// Its bricks.
    pub bricks: Vec<DraftBrick>,
    /// The secret key it is signed with.
    pub key: [u8; 32],
    /// The secret key of the second signature.
    pub second_key: Option<[u8; 32]>,
}

/// The public key of a secret one.
#[must_use]
pub fn public(secret: &[u8; 32]) -> [u8; 32] {
    let mut public = [0; 32];
    secret_to_public(&mut public, secret);
    public
}

/// # Panics
/// When this cannot be a name.
#[must_use]
pub fn name(text: &str) -> Name {
    let mut bytes = [0; 32];
    bytes[..text.len()].copy_from_slice(text.as_bytes());
    Name::new(bytes).expect("a good name")
}

impl Draft {
    /// The bytes of the signed plan.
    ///
    /// # Panics
    /// When a plan cannot hold this.
    #[must_use]
    pub fn signed(&self) -> Vec<u8> {
        let mut plan = Plan::new();
        plan.number = self.number;
        plan.mode = self.mode;
        plan.machine = name(&self.machine);
        plan.monitor = self.monitor;
        plan.control = self.control;
        for brick in &self.bricks {
            let brick = Brick {
                name: name(&brick.name),
                first_core: brick.first_core,
                cores: brick.cores,
            };
            plan.add_brick(brick).expect("room for a brick");
        }
        for (brick, of) in self.bricks.iter().enumerate() {
            for range in &of.ranges {
                let region = Region {
                    brick,
                    base: range.base,
                    len: range.len,
                    start: range.start,
                };
                let program = Program {
                    len: range.program.len() as u64,
                    digest: sha256(&range.program),
                };
                plan.add_range(region, program).expect("room for a range");
            }
        }
        let mut bytes = vec![0; LONGEST];
        let end = write(&plan, &mut bytes).expect("room for a plan");
        bytes.truncate(end);
        let keys = [Some(self.key), self.second_key];
        for (at, key) in (0..).step_by(64).zip(keys) {
            if let Some(key) = key {
                let signature = sign(&bytes[SIGNED..], &key).expect("signed");
                bytes[at..at + 64].copy_from_slice(&signature);
            }
        }
        bytes
    }
}
