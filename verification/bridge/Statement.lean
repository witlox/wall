/-
  The bridge between the Rust functions and the theorem.

  `theorem/Statement.lean` speaks about a machine with frames and owners. The
  contracts in `*/Spec.lean` speak about numbers. This file says what the code
  around the functions has to do (`W1` to `W8` in `specs/architecture/architecture.md`),
  and claims that a monitor that does it takes only steps of that machine. `Proof.lean`
  proves the claims. The scenarios have to show the assumptions: nothing here proves
  that the code keeps them.

  Left out:
  * Channels and devices. They come with their own contracts.
  * That a brick finds its memory where the plan says, that two ranges of one brick do not
    meet (`I-M7`), and that it gets its cores. A brick without that does not work, but
    harms nobody.
  * Which plan is accepted: signatures and numbers (`I-S1`, `I-S4`), and that the plan has
    a control brick (`I-S7`). Also that the plan that starts is the one that was accepted.
    If it is not, a brick can stay down.
  * That a late report about an earlier start of a brick does not end the new one (`I-F7`).
  * A plan for another monitor, which ends all bricks (`I-S13`).
  * What a core keeps in its registers from an earlier brick (`I-R2`).
  * That the monitor knows the truth about the machine (`W9`): what is usable, that `own`
    is all the memory it uses itself, and that a core number stands for a whole core with
    all its hyperthreads.

  `RegionSpec`, `PageSpec`, `TableSpec` and `WallSpec` are the contracts of the units.
-/
import Statement
import RegionSpec
import PageSpec
import TableSpec
import WallSpec

namespace Wall.Bridge

/-! ## What a plan says -/

/-- The brick sees the memory `[base, base + len)` of the machine at `start`. -/
structure Range where
  base : Nat
  len : Nat
  start : Nat

/-- A frame of the model is a page of 4 KB. All of it is in the range. -/
def Range.covers (r : Range) (f : Frame) : Bool :=
  decide (r.base ≤ f * 4096 ∧ f * 4096 + 4096 ≤ r.base + r.len)

/-- Some of the frame is in the range. -/
def Range.touches (r : Range) (f : Frame) : Bool :=
  decide (0 < r.len ∧ r.base < f * 4096 + 4096 ∧ f * 4096 < r.base + r.len)

/-- One brick of a plan. It gets `cores` cores from `firstCore` on. `image` is what the
    plan says is in its memory: its program, and 0 elsewhere. -/
structure Brick where
  name : BrickId
  ranges : List Range
  firstCore : Nat
  cores : Nat
  image : Frame → Nat

def Brick.has (b : Brick) (f : Frame) : Bool := b.ranges.any (·.covers f)
def Brick.hasCore (b : Brick) (core : Nat) : Prop :=
  b.firstCore ≤ core ∧ core < b.firstCore + b.cores

/-- `control` is the name of the control brick. -/
structure Plan where
  bricks : List Brick
  control : BrickId

/-! ## What the hardware does (A1) -/

/-- What is really so in the machine. `word` is the 8 bytes at an address of the monitor's
    memory. `on` says whose tables a core uses, is about to use, or still has cached, also
    while the core is idle, and `root` is the table where it starts. -/
structure Hardware where
  word : Nat → Nat
  on : Nat → Option BrickId
  root : Nat → Nat

/-- The parts of an entry: its address (bits 12 to 51), whether it is there (bit 0),
    and whether it is a page although tables could follow (bit 7). -/
def address (w : Nat) : Nat := w / 4096 % 1099511627776 * 4096
def present (w : Nat) : Prop := w % 2 = 1
def large (w : Nat) : Prop := w / 128 % 2 = 1

/-- The entry for `g` in the table of `level` at `t`. -/
def entry (word : Nat → Nat) (level t g : Nat) : Nat :=
  word (t + 8 * (g / (4096 * 512 ^ (level - 1)) % 512))

/-- A core that starts at the table `t` of `level` and wants `g` can reach the address
    `h` of the machine. Rights are left out, so this allows more than the CPU does. -/
inductive Walk (word : Nat → Nat) : Nat → Nat → Nat → Nat → Prop where
  | small {t g} : present (entry word 1 t g) → Walk word 1 t g (address (entry word 1 t g) + g % 4096)
  | large2 {t g} : present (entry word 2 t g) → large (entry word 2 t g) →
      Walk word 2 t g (address (entry word 2 t g) + g % 2097152)
  | large3 {t g} : present (entry word 3 t g) → large (entry word 3 t g) →
      Walk word 3 t g (address (entry word 3 t g) + g % 1073741824)
  | down {level t g h} : present (entry word (level + 2) t g) → ¬ large (entry word (level + 2) t g) →
      Walk word (level + 1) (address (entry word (level + 2) t g)) g h → Walk word (level + 2) t g h

/-- This core can reach the address `h` of the machine. The four levels are the setting
    of the CPU that `I-M6` asks for. -/
def Hardware.reaches (x : Hardware) (core h : Nat) : Prop := ∃ g, Walk x.word 4 (x.root core) g h

/-! ## What the monitor remembers -/

/-- The part of the monitor's memory for the tables of one brick, level by level, and its
    table of level 4. -/
structure Tables where
  area : Nat → Nat
  areaLen : Nat → Nat
  root : Nat

def Tables.has (t : Tables) (a : Nat) : Prop :=
  ∃ level, 1 ≤ level ∧ level ≤ 4 ∧ t.area level ≤ a ∧ a < t.area level + t.areaLen level

/-- `own` is the monitor's own memory, `usable` the stretches of memory that the firmware
    calls usable, and `cores` how many cores there are. `plan` is the plan in force and
    `up` says which of its bricks have started and not ended. `ending` marks those that the
    monitor has to end. `left` marks memory that waits for a start with something in it.
    `mem` is what is in the memory for bricks, and `hw` the rest of the hardware. -/
structure State where
  own : Range
  usable : List Range
  cores : Nat
  plan : Plan
  up : BrickId → Bool
  ending : BrickId → Bool
  left : Frame → Bool
  tables : BrickId → Tables
  mem : Frame → Nat
  hw : Hardware

/-- The frames that bricks can get. All others are the monitor's: its own memory, what the
    firmware keeps, and registers of devices. -/
def State.forBricks (s : State) (f : Frame) : Bool := s.usable.any (·.covers f) && !s.own.touches f

/-- The running brick that has this frame. -/
def State.holder (s : State) (f : Frame) : Option Brick :=
  s.plan.bricks.find? fun b => s.up b.name && b.has f

/-- The machine of the theorem that this state stands for. -/
def State.machine (s : State) : Machine where
  mem := s.mem
  owner f := if s.forBricks f then
    match s.holder f with
    | some b => .brick b.name
    | none => if s.left f then .handover else .free
    else .monitor
  maps u f := s.plan.bricks.any fun b => decide (b.name = u) && (s.up b.name && b.has f)
  dev _ := none
  dma _ _ := false

/-- Some core that uses the tables of brick `u` can reach an address in frame `f`. This is
    about the hardware, also when the monitor believes that `u` has ended. -/
def State.reaches (s : State) (u : BrickId) (f : Frame) : Prop :=
  ∃ core h, s.hw.on core = some u ∧ s.hw.reaches core h ∧ h / 4096 = f

/-! ## What the code around the functions has to do -/

/-- **W1.** Each brick of a plan was compared with every other one and with the monitor's
    memory. The numbers are the arguments of the calls, and `true` is the answer. -/
structure Compared (s : State) (plan : Plan) : Prop where
  /-- `I-S19`. Equal numbers, so no contract. -/
  names : ∀ a ∈ plan.bricks, ∀ b ∈ plan.bricks, a.name = b.name → a = b
  usable : ∀ a ∈ plan.bricks, ∀ r ∈ a.ranges, ∃ m ∈ s.usable,
    PageSpec.SatisfiesUsable r.base r.len r.start m.base (m.base + m.len) true
  ownKept : ∀ a ∈ plan.bricks, ∀ r ∈ a.ranges,
    RegionSpec.SatisfiesDisjoint s.own.base s.own.len r.base r.len true
  apart : ∀ a ∈ plan.bricks, ∀ b ∈ plan.bricks, a.name ≠ b.name → ∀ r ∈ a.ranges, ∀ q ∈ b.ranges,
    RegionSpec.SatisfiesDisjoint r.base r.len q.base q.len true
  coresExist : ∀ a ∈ plan.bricks, RegionSpec.SatisfiesFits a.firstCore a.cores s.cores true
  coresApart : ∀ a ∈ plan.bricks, ∀ b ∈ plan.bricks, a.name ≠ b.name →
    RegionSpec.SatisfiesDisjoint a.firstCore a.cores b.firstCore b.cores true

/-- **W2.** The memory for the tables is the monitor's own. Every word in the part for a
    level is 0, or came from `leaf` for a range of this brick, or from `link` for the
    level below. -/
structure Built (own : Range) (word : Nat → Nat) (t : Tables) (b : Brick) : Prop where
  mine : ∀ level, 1 ≤ level → level ≤ 4 →
    own.base ≤ t.area level ∧ t.area level + t.areaLen level ≤ own.base + own.len
  words : ∀ level a i, 1 ≤ level → level ≤ 4 → a % 4096 = 0 →
    t.area level ≤ a → a + 4096 ≤ t.area level + t.areaLen level → i < 512 →
    word (a + 8 * i) = 0 ∨
    (level ≤ 2 ∧ ∃ r ∈ b.ranges, ∃ g,
      TableSpec.SatisfiesLeaf level g r.start r.len r.base (word (a + 8 * i))) ∨
    (2 ≤ level ∧ ∃ next, TableSpec.SatisfiesLink level next (t.area (level - 1))
      (t.areaLen (level - 1)) (word (a + 8 * i)))
  root : t.root % 4096 = 0 ∧ t.area 4 ≤ t.root ∧ t.root + 4096 ≤ t.area 4 + t.areaLen 4

/-- The new plan has the brick `u` exactly as the plan in force has it. -/
def State.keeps (s : State) (plan : Plan) (u : BrickId) : Prop :=
  ∃ b ∈ plan.bricks, b ∈ s.plan.bricks ∧ b.name = u

/-- **W6.** For each name `brick_ends` was asked with the truth about it, and it answered
    `ends`. -/
def EndsAsked (s : State) (plan : Plan) (ends : BrickId → Bool) : Prop :=
  ∃ named same : BrickId → Bool, ∀ u,
    (named u = true ↔ ∃ b ∈ plan.bricks, b.name = u) ∧ (same u = true ↔ s.keeps plan u) ∧
    WallSpec.SatisfiesEnds (s.up u) (named u) (same u) (ends u)

/-- **W6.** The same for `brick_starts`. -/
def StartsAsked (s : State) (plan : Plan) (starts : BrickId → Bool) : Prop :=
  ∃ named same : BrickId → Bool, ∀ u,
    (named u = true ↔ ∃ b ∈ plan.bricks, b.name = u) ∧ (same u = true ↔ s.keeps plan u) ∧
    WallSpec.SatisfiesStarts (s.up u) (named u) (same u) (decide (u = plan.control)) (starts u)

/-- What the monitor did for the new bricks. After it, `on` and `root` are how the cores
    are. -/
structure Prepared (s : State) (plan : Plan) (starts : BrickId → Bool) (tables : BrickId → Tables)
    (on : Nat → Option BrickId) (root : Nat → Nat) : Prop where
  built : ∀ b ∈ plan.bricks, starts b.name = true → Built s.own s.hw.word (tables b.name) b
  /-- **W3.** A core is left alone, or it is a core of a new brick and starts at that
      brick's own table of level 4. -/
  placed : ∀ core, (on core = s.hw.on core ∧ root core = s.hw.root core) ∨
    ∃ b ∈ plan.bricks, starts b.name = true ∧ b.hasCore core ∧ on core = some b.name ∧
      root core = (tables b.name).root
  /-- **W5.** All the memory of a new brick holds what the plan names. The code compares
      digests, which rests on A6. -/
  programs : ∀ b ∈ plan.bricks, starts b.name = true → ∀ f, b.has f = true → s.mem f = b.image f

/-! ## What happens -/

inductive Event where
  | write (u : BrickId) (f : Frame) (x : Nat)
  | trapped (u : BrickId)
  | accepted (plan : Plan)
  | halted (core : Nat)
  | ended (u : BrickId) (left : Frame → Bool)
  | wrote (word : Nat → Nat)
  | put (into : Frame → Bool) (what : Frame → Nat)
  | started (plan : Plan) (starts : BrickId → Bool)

/-- A core no longer uses the tables of its brick, is not about to, and has nothing of them
    cached. -/
def State.afterHalt (s : State) (core : Nat) : State :=
  { s with hw := { s.hw with on := fun c => if c = core then none else s.hw.on c } }

/-- **W4.** A brick has ended. What it does not leave is wiped. -/
def State.afterEnd (s : State) (u : BrickId) (left : Frame → Bool) : State :=
  { s with
    up := fun w => if w = u then false else s.up w
    ending := fun w => if w = u then false else s.ending w
    left := fun f => if s.machine.owner f = .brick u then left f else s.left f
    mem := fun f => if (s.machine.owner f = .brick u ∧ left f = false) ∨ s.machine.owner f = .free
      then 0 else s.mem f }

/-- The monitor puts a program into memory that nobody holds. -/
def State.afterPut (s : State) (into : Frame → Bool) (what : Frame → Nat) : State :=
  { s with
    left := fun f => into f || s.left f
    mem := fun f => if into f = true then what f else s.mem f }

/-- The new plan is in force and its new bricks run, all at once. What was left and is
    not used is wiped (**W4**). -/
def State.afterStart (s : State) (plan : Plan) (starts : BrickId → Bool)
    (tables : BrickId → Tables) (on : Nat → Option BrickId) (root : Nat → Nat) : State where
  own := s.own
  usable := s.usable
  cores := s.cores
  plan := plan
  up := fun u => s.up u || starts u
  ending := s.ending
  left := fun _ => false
  tables := fun u => if starts u = true then tables u else s.tables u
  mem := fun f => if s.machine.owner f = .handover ∧
      ¬ (plan.bricks.any fun b => starts b.name && b.has f) = true then 0 else s.mem f
  hw := ⟨s.hw.word, on, root⟩

/-- What can happen, with what has to be true for it. **W8**: what is asked for a start is
    true at the start, and not only when the plan was checked. -/
inductive Happens : State → Event → State → Prop where
  /-- A brick writes where the hardware lets it. -/
  | write {s u f x} : s.reaches u f →
      Happens s (.write u f x) { s with mem := fun g => if g = f then x else s.mem g }
  /-- A brick did something on one of its own cores that ends it (`I-F1`), or shut down. -/
  | trapped {s u core} : s.hw.on core = some u →
      Happens s (.trapped u) { s with ending := fun w => if w = u then true else s.ending w }
  /-- A new plan is accepted. The bricks that it does not keep have to end. -/
  | accepted {s plan ends} : Compared s plan → EndsAsked s plan ends →
      Happens s (.accepted plan) { s with ending := fun u => s.ending u || ends u }
  /-- **W6.** The monitor stops a core only when its brick has to end. -/
  | halted {s core u} : s.hw.on core = some u → s.ending u = true →
      Happens s (.halted core) (s.afterHalt core)
  /-- **W4.** The monitor calls a brick ended, and wipes, only when it has to end and no
      core uses its tables any more. -/
  | ended {s u left} : s.ending u = true → (∀ core, s.hw.on core ≠ some u) →
      Happens s (.ended u left) (s.afterEnd u left)
  /-- **W2.** The monitor writes its own memory, for example new tables. It changes no word
      in the tables of a running brick. -/
  | wrote {s word} : (∀ v, s.up v = true → ∀ a, (s.tables v).has a → word a = s.hw.word a) →
      Happens s (.wrote word) { s with hw := { s.hw with word := word } }
  | put {s into what} : (∀ f, into f = true →
        s.machine.owner f = .free ∨ s.machine.owner f = .handover) →
      Happens s (.put into what) (s.afterPut into what)
  /-- All bricks that the plan does not keep have ended: `brick_ends` says no to all. -/
  | started {s plan starts tables on root} : Compared s plan → EndsAsked s plan (fun _ => false) →
      StartsAsked s plan starts → Prepared s plan starts tables on root →
      Happens s (.started plan starts) (s.afterStart plan starts tables on root)

/-- **W7.** The machine after boot: nothing runs, and all memory for bricks that does not
    wait for the first start is wiped. -/
structure Booted (s : State) : Prop where
  nothing : s.plan.bricks = [] ∧ ∀ u, s.up u = false ∧ s.ending u = false
  cores : ∀ core, s.hw.on core = none
  wiped : ∀ f, s.forBricks f = true → s.left f = false → s.mem f = 0

/-- Everything that can happen from boot on. -/
inductive Reachable : State → Prop where
  | boot {s} : Booted s → Reachable s
  | next {s e s'} : Reachable s → Happens s e s' → Reachable s'

/-! ## The claims -/

/-- What an event is in the model, if it is anything there. -/
def Stands : Event → Action → Prop
  | .write u f x, a => a = .cpu u f x
  | .ended u left, a => a = .stop u left
  | .put into what, a => a = .place into what
  | .started plan starts, a => ∃ r, a = .start r ∧ r.isNew = starts ∧
      ∀ b ∈ plan.bricks, starts b.name = true → ∀ f, b.has f = true →
        r.grant f = .brick b.name ∧ r.image f = b.image f
  | _, _ => False

/-- The model knows nothing of these: a trap, an accepted plan, a core that stops, and the
    monitor's own memory. -/
def Unseen : Event → Prop
  | .trapped _ | .accepted _ | .halted _ | .wrote _ => True
  | _ => False

/-- Each thing that happens is the step of the theorem's machine that it stands for, or
    changes nothing there, and that machine keeps the rules `WF`. -/
def FollowsTheModel : Prop :=
  ∀ s, Reachable s → WF s.machine ∧ ∀ e s', Happens s e s' →
    (∃ a, Stands e a ∧ Step s.machine a s'.machine) ∨ (Unseen e ∧ s'.machine = s.machine)

/-- What a core of a brick can really reach is memory that the plan gives to this brick.
    So it is not the monitor's and not another brick's. -/
def ReachIsOwn : Prop :=
  ∀ s, Reachable s → ∀ u f, s.reaches u f →
    s.machine.owner f = .brick u ∧ ∀ v, v ≠ u → ¬ s.reaches v f

/-- No core that runs a brick can reach a page table of a running brick, its own or
    another's. So no brick can write one. -/
def TablesOutOfReach : Prop :=
  ∀ s, Reachable s → ∀ core u h, s.hw.on core = some u → s.hw.reaches core h →
    ∀ v, s.up v = true → ¬ (s.tables v).has h

/-- What a brick can reach is memory that the firmware calls usable (`I-E5`). -/
def ReachIsUsable : Prop :=
  ∀ s, Reachable s → ∀ core u h, s.hw.on core = some u → s.hw.reaches core h →
    ∃ m ∈ s.usable, m.base ≤ h ∧ h < m.base + m.len

/-- A core that runs a brick exists, is one that the plan gives to this brick, and the plan
    gives it to no other (`I-K1`, `I-K3`). -/
def CoresApart : Prop :=
  ∀ s, Reachable s → ∀ core u, s.hw.on core = some u → core < s.cores ∧
    ∃ b ∈ s.plan.bricks, b.name = u ∧ b.hasCore core ∧
      ∀ c ∈ s.plan.bricks, c.name ≠ u → ¬ c.hasCore core

/-- **No residue, for this monitor.** All that a new brick can reach holds what the plan
    names: its program, and nothing elsewhere (`I-R4`). -/
def NewBrickIsAsPlanned : Prop :=
  ∀ s, Reachable s → ∀ plan starts s', Happens s (.started plan starts) s' →
    ∀ b ∈ plan.bricks, starts b.name = true → ∀ f, s'.reaches b.name f → s'.mem f = b.image f

/-- What others do, the monitor included: anything but a write by `v`, a trap of `v`, and a
    new plan that does not keep `v`. That the monitor stops `v` is not excluded here. -/
def Others (s : State) (v : BrickId) : Event → Prop
  | .write u _ _ => u ≠ v
  | .trapped u => u ≠ v
  | .accepted plan => s.keeps plan v
  | _ => True

inductive OthersRun (v : BrickId) : State → State → Prop where
  | nil {s} : OthersRun v s s
  | cons {s e s' s''} : Happens s e s' → Others s v e → OthersRun v s' s'' → OthersRun v s s''

/-- **Isolation, for this monitor.** Whatever the others do, and whichever plans come that
    keep the running brick `v`: it keeps running on the same cores, each core reaches what
    it reached, and all memory of `v` stays its own with the same content. So a brick ends
    only by its own doing or by a plan (`I-S9`). -/
def BrickIsIsolated : Prop :=
  ∀ v s s', Reachable s → s.up v = true → s.ending v = false → OthersRun v s s' →
    s'.up v = true ∧ s'.ending v = false ∧
    (∀ core, s.hw.on core = some v →
      s'.hw.on core = some v ∧ ∀ h, s.hw.reaches core h → s'.hw.reaches core h) ∧
    ∀ f, s.machine.owner f = .brick v → s'.machine.owner f = .brick v ∧ s'.mem f = s.mem f

/-- `leaf` refuses no page of a range that `range_usable` accepts. -/
def UsableIsMapped : Prop :=
  ∀ base len start low high, PageSpec.SatisfiesUsable base len start low high true →
    ∀ guest, start ≤ guest → guest < start + len → guest % 4096 = 0 →
      ∀ word, TableSpec.SatisfiesLeaf 1 guest start len base word → word ≠ 0

end Wall.Bridge
