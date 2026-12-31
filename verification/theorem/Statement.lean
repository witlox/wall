/-
  What isolation means, stated over an abstract machine before any of the
  engine or the monitor exists. This file holds definitions and claims only and
  needs the owner's approval to change (`make approved`). `Proof.lean` proves
  the claims. The prose version is `specs/theorem.md`.

  What is modelled: memory frames, who owns each frame, what the second-stage
  page tables allow each brick, which brick holds each device, and what the IOMMU
  allows each device. What is NOT modelled is listed in `specs/theorem.md` §5:
  caches and timing, interrupts between cores, multi-step page-table updates,
  and that real hardware obeys its tables (axioms A1 and A2).

  Lean core only.
-/

namespace Wall

/-- The name a signed plan gives a brick. A replacement carries the same name. -/
abbrev BrickId := Nat
abbrev Frame := Nat
abbrev DevId := Nat

/-- D2. Every frame has exactly one owner entry. A channel has exactly two ends. -/
inductive Owner where
  | free
  | monitor
  | brick (u : BrickId)
  | chan (a b : BrickId)
deriving DecidableEq

/-- Whether brick `u` may use a frame with this owner. -/
def Owner.holds : Owner → BrickId → Bool
  | .brick w, u => decide (w = u)
  | .chan a b, u => decide (a = u) || decide (b = u)
  | _, _ => false

/-- D3. The machine as the monitor sees it. `maps` is what the second-stage
    tables allow, `dma` what the IOMMU allows. Neither is assumed to agree with
    `owner`: that agreement is `WF`, and it has to be kept. -/
structure Machine where
  mem : Frame → Nat
  owner : Frame → Owner
  maps : BrickId → Frame → Bool
  dev : DevId → Option BrickId
  dma : DevId → Frame → Bool

/-- The rules the monitor's code has to discharge (I-M1, I-D1, I-R1). -/
structure WF (m : Machine) : Prop where
  /-- I-M1: a brick maps only frames it holds. -/
  mapped : ∀ u f, m.maps u f = true → (m.owner f).holds u = true
  /-- I-D1: a device reaches only what the brick that holds it reaches. -/
  dma : ∀ d f, m.dma d f = true → ∃ u, m.dev d = some u ∧ m.maps u f = true
  /-- I-R1: a free frame holds nothing. -/
  wiped : ∀ f, m.owner f = .free → m.mem f = 0

/-- A start request: a group of new bricks, started together (D5). `grant` hands
    out free frames. `joins` names channels whose other end is still running, for
    a brick that replaces one that stopped. -/
structure Request where
  isNew : BrickId → Bool
  grant : Frame → Owner
  joins : Frame → Bool
  devs : DevId → Option BrickId

/-- I-E1, I-E2: when the monitor may accept a request. -/
structure Admit (m : Machine) (r : Request) : Prop where
  stopped : ∀ u, r.isNew u = true → ∀ f, m.maps u f = false
  idle : ∀ u, r.isNew u = true → ∀ d, m.dev d ≠ some u
  onlyFree : ∀ f, r.grant f ≠ .free → m.owner f = .free
  onlyNew : ∀ f u, (r.grant f).holds u = true → r.isNew u = true
  /-- I-C4: a channel is joined only by its own missing end, while the other runs. -/
  joinsOwn : ∀ f, r.joins f = true → ∃ u v, r.isNew u = true ∧ m.maps v f = true ∧
    (m.owner f = .chan u v ∨ m.owner f = .chan v u)
  devNew : ∀ d u, r.devs d = some u → r.isNew u = true ∧ m.dev d = none

def write (m : Machine) (f : Frame) (x : Nat) : Machine :=
  { m with mem := fun g => if g = f then x else m.mem g }

/-- What a new brick `u` gets: the frames granted to it and the channels it joins. -/
def Request.gets (r : Request) (m : Machine) (u : BrickId) (f : Frame) : Bool :=
  (r.grant f).holds u || (r.joins f && (m.owner f).holds u)

def start (m : Machine) (r : Request) : Machine where
  mem := m.mem
  owner f := if r.grant f = .free then m.owner f else r.grant f
  maps u f := if r.isNew u = true then r.gets m u f else m.maps u f
  dev d := match r.devs d with | some u => some u | none => m.dev d
  dma d f := match r.devs d with | some u => r.gets m u f | none => m.dma d f

/-- Who owns frame `f` once `u` has stopped. A channel stays a channel while its
    other end still uses it, so the running end loses nothing and a replacement
    can join. When both ends are gone the frame is free. -/
def ownerAfterStop (m : Machine) (u : BrickId) (f : Frame) : Owner :=
  match m.owner f with
  | .brick w => if w = u then .free else .brick w
  | .chan a b =>
      if a = u then (if b ≠ u ∧ m.maps b f = true then .chan a b else .free)
      else if b = u then (if m.maps a f = true then .chan a b else .free)
      else .chan a b
  | o => o

def stop (m : Machine) (u : BrickId) : Machine where
  mem f := if ownerAfterStop m u f = .free then 0 else m.mem f
  owner f := ownerAfterStop m u f
  maps w f := if w = u then false else m.maps w f
  dev d := if m.dev d = some u then none else m.dev d
  dma d f := if m.dev d = some u then false else m.dma d f

/-- Who does what. There is no action by which a brick asks the monitor for
    anything: that is the "no calls" rule, by construction. -/
inductive Action where
  | cpu (u : BrickId) (f : Frame) (x : Nat)
  | device (d : DevId) (f : Frame) (x : Nat)
  | start (r : Request)
  | stop (u : BrickId)

/-- The only steps. A memory access the tables refuse is not a step: it ends the
    brick, which is `stop`. -/
inductive Step (m : Machine) : Action → Machine → Prop where
  | cpu {u f x} : m.maps u f = true → Step m (.cpu u f x) (write m f x)
  | device {d f x} : m.dma d f = true → Step m (.device d f x) (write m f x)
  | start {r} : Admit m r → Step m (.start r) (Wall.start m r)
  | stop {u} : Step m (.stop u) (Wall.stop m u)

/-! ## The claims -/

/-- D6. Two bricks are connected when they are the two ends of a channel. -/
def Connected (m : Machine) (u v : BrickId) : Prop :=
  ∃ f, m.owner f = .chan u v ∨ m.owner f = .chan v u

/-- D7. The actions of others: not `v`'s own, not its devices', not by a brick it
    has a channel with, and not the start or stop of `v` itself. -/
def Foreign (m : Machine) (v : BrickId) : Action → Prop
  | .cpu u _ _ => u ≠ v ∧ ¬ Connected m u v
  | .device d _ _ => ∀ u, m.dev d = some u → u ≠ v ∧ ¬ Connected m u v
  | .start r => r.isNew v = false
  | .stop u => u ≠ v

/-- D8. `v` sees the same: the same frames are reachable, with the same content. -/
def SameView (v : BrickId) (m m' : Machine) : Prop :=
  (∀ f, m'.maps v f = m.maps v f) ∧ (∀ f, m.maps v f = true → m'.mem f = m.mem f)

/-- Any number of steps, all foreign to `v`. -/
inductive Run (v : BrickId) : Machine → Machine → Prop where
  | nil (m) : Run v m m
  | cons {m m' m'' a} : Step m a m' → Foreign m v a → Run v m' m'' → Run v m m''

/-- **(M) (D) Isolation.** Whatever bricks without a channel to `v` do, on their
    cores or through their devices, and whichever other bricks start and stop,
    `v` cannot tell: it reaches the same frames with the same content. Read from
    the acting side this is integrity, from the observing side confidentiality. -/
def Isolation : Prop :=
  ∀ (v : BrickId) (m m' : Machine), WF m → Run v m m' → WF m' ∧ SameView v m m'

/-- **(R) No residue.** Everything a newly started brick can reach is empty, except
    a channel it joins, whose other end `v` is running and may have written there. -/
def NoResidue : Prop :=
  ∀ (m : Machine) (r : Request) (u : BrickId) (f : Frame), WF m → Admit m r →
    r.isNew u = true → (start m r).maps u f = true →
    (start m r).mem f = 0 ∨
      ∃ v, m.maps v f = true ∧ (m.owner f = .chan u v ∨ m.owner f = .chan v u)

/-- **(C) A channel outlives one end.** When `u` stops, a channel that `v` still
    uses stays a channel between the same two names, with the same content. -/
def ChannelSurvives : Prop :=
  ∀ (m : Machine) (u v : BrickId) (f : Frame), u ≠ v → m.maps v f = true →
    (m.owner f = .chan u v ∨ m.owner f = .chan v u) →
    (stop m u).owner f = m.owner f ∧ (stop m u).maps v f = true ∧
      (stop m u).mem f = m.mem f

/-- **(E) Fixed envelope.** No step gives a running brick a frame it did not have. -/
def EnvelopeNeverGrows : Prop :=
  ∀ (m m' : Machine) (a : Action) (u : BrickId) (f : Frame), Step m a m' →
    (∃ g, m.maps u g = true) → m'.maps u f = true → m.maps u f = true

end Wall
