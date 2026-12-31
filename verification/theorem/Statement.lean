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

/-- D2. Every frame has exactly one owner entry. A channel has exactly two ends.
    `handover` is memory that no brick holds and that waits for a start with something
    in it: a brick left it when it stopped, or the monitor put it there. -/
inductive Owner where
  | free
  | monitor
  | handover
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
    out frames, and `image` is what the signed plan says is in them: the program, or
    0 for blank. `joins` names channels whose other end is still running, for a
    brick that replaces one that stopped. -/
structure Request where
  isNew : BrickId → Bool
  grant : Frame → Owner
  image : Frame → Nat
  joins : Frame → Bool
  devs : DevId → Option BrickId

/-- I-E1, I-E2: when the monitor may accept a request. -/
structure Admit (m : Machine) (r : Request) : Prop where
  stopped : ∀ u, r.isNew u = true → ∀ f, m.maps u f = false
  idle : ∀ u, r.isNew u = true → ∀ d, m.dev d ≠ some u
  /-- I-E3 -/
  onlyUnheld : ∀ f, r.grant f ≠ .free → m.owner f = .free ∨ m.owner f = .handover
  /-- I-R4: a free frame is blank, so the plan has to say so. -/
  blank : ∀ f, r.grant f ≠ .free → m.owner f = .free → r.image f = 0
  /-- I-R4: what was handed over is what the plan names. -/
  checked : ∀ f, r.grant f ≠ .free → m.owner f = .handover → m.mem f = r.image f
  onlyNew : ∀ f u, r.grant f = .brick u → r.isNew u = true
  /-- I-C5: one end of a new channel may be missing. Its place is kept for that name. -/
  oneEndNew : ∀ f a b, r.grant f = .chan a b → r.isNew a = true ∨ r.isNew b = true
  /-- I-C5: and it is really missing. A running brick gets no new channel. -/
  othersAbsent : ∀ f u, (r.grant f).holds u = true → r.isNew u = true ∨ ∀ g, m.maps u g = false
  /-- I-E3: what is handed out goes to a brick, not to the monitor or back to nobody. -/
  toBrick : ∀ f, r.grant f ≠ .free → ∃ u, (r.grant f).holds u = true
  /-- I-C1: the two ends of a channel are two bricks. -/
  twoEnds : ∀ f a b, r.grant f = .chan a b → a ≠ b
  /-- I-C4: a channel is joined only by its own missing end, while the other runs. -/
  joinsOwn : ∀ f, r.joins f = true → ∃ u v, r.isNew u = true ∧ m.maps v f = true ∧
    (m.owner f = .chan u v ∨ m.owner f = .chan v u)
  devNew : ∀ d u, r.devs d = some u → r.isNew u = true ∧ m.dev d = none

def write (m : Machine) (f : Frame) (x : Nat) : Machine :=
  { m with mem := fun g => if g = f then x else m.mem g }

/-- What a new brick `u` gets: the frames granted to it and the channels it joins. -/
def Request.gets (r : Request) (m : Machine) (u : BrickId) (f : Frame) : Bool :=
  (r.grant f).holds u || (r.joins f && (m.owner f).holds u)

/-- What was handed over and is not used is wiped and becomes free (I-R3). -/
def start (m : Machine) (r : Request) : Machine where
  mem f := if r.grant f = .free ∧ m.owner f = .handover then 0 else m.mem f
  owner f := if r.grant f = .free then
      (if m.owner f = .handover then .free else m.owner f) else r.grant f
  maps u f := if r.isNew u = true then r.gets m u f else m.maps u f
  dev d := match r.devs d with | some u => some u | none => m.dev d
  dma d f := match r.devs d with | some u => r.gets m u f | none => m.dma d f

/-- Who owns frame `f` once `u` has stopped. A channel stays a channel while its
    other end still uses it, so the running end loses nothing and a replacement
    can join. When both ends are gone the frame is free. `left` marks what `u`
    leaves for the next brick. It can only leave memory that was its own. -/
def ownerAfterStop (m : Machine) (u : BrickId) (left : Frame → Bool) (f : Frame) : Owner :=
  match m.owner f with
  | .brick w => if w = u then (if left f = true then .handover else .free) else .brick w
  | .chan a b =>
      if a = u then (if b ≠ u ∧ m.maps b f = true then .chan a b else .free)
      else if b = u then (if m.maps a f = true then .chan a b else .free)
      else .chan a b
  | o => o

def stop (m : Machine) (u : BrickId) (left : Frame → Bool) : Machine where
  mem f := if ownerAfterStop m u left f = .free then 0 else m.mem f
  owner f := ownerAfterStop m u left f
  maps w f := if w = u then false else m.maps w f
  dev d := if m.dev d = some u then none else m.dev d
  dma d f := if m.dev d = some u then false else m.dma d f

/-- The monitor puts content of its own choice into the frames `into` marks, for a
    start that follows: the first programs at boot, or the program it kept to start
    the control brick again (I-S6). The start still checks it against the plan. -/
def place (m : Machine) (into : Frame → Bool) (what : Frame → Nat) : Machine where
  mem f := if into f = true then what f else m.mem f
  owner f := if into f = true then .handover else m.owner f
  maps := m.maps
  dev := m.dev
  dma := m.dma

/-- Who does what. There is no action by which a brick asks the monitor for
    anything: that is the "no calls" rule, by construction. -/
inductive Action where
  | cpu (u : BrickId) (f : Frame) (x : Nat)
  | device (d : DevId) (f : Frame) (x : Nat)
  | start (r : Request)
  | stop (u : BrickId) (left : Frame → Bool)
  | place (into : Frame → Bool) (what : Frame → Nat)

/-- The only steps. A memory access the tables refuse is not a step: it ends the
    brick, which is `stop`. -/
inductive Step (m : Machine) : Action → Machine → Prop where
  | cpu {u f x} : m.maps u f = true → Step m (.cpu u f x) (write m f x)
  | device {d f x} : m.dma d f = true → Step m (.device d f x) (write m f x)
  | start {r} : Admit m r → Step m (.start r) (Wall.start m r)
  | stop {u left} : Step m (.stop u left) (Wall.stop m u left)
  | place {into what} : (∀ f, into f = true → m.owner f = .free ∨ m.owner f = .handover) →
      Step m (.place into what) (Wall.place m into what)

/-! ## The claims -/

/-- D6. Two bricks are connected when they are the two ends of a channel and both can
    reach it. A name that is left on a channel does not count. -/
def Connected (m : Machine) (u v : BrickId) : Prop :=
  ∃ f, m.maps u f = true ∧ m.maps v f = true ∧ (m.owner f = .chan u v ∨ m.owner f = .chan v u)

/-- D7. The actions of others: not `v`'s own, not its devices', not by a brick it
    has a channel with, and not the start or stop of `v` itself. -/
def Foreign (m : Machine) (v : BrickId) : Action → Prop
  | .cpu u _ _ => u ≠ v ∧ ¬ Connected m u v
  | .device d _ _ => ∀ u, m.dev d = some u → u ≠ v ∧ ¬ Connected m u v
  | .start r => r.isNew v = false
  | .stop u _ => u ≠ v
  | .place _ _ => True

/-- D8. `v` sees the same: the same frames are reachable, with the same content. -/
def SameView (v : BrickId) (m m' : Machine) : Prop :=
  (∀ f, m'.maps v f = m.maps v f) ∧ (∀ f, m.maps v f = true → m'.mem f = m.mem f)

/-- Any number of steps, all foreign to `v`. -/
inductive Run (v : BrickId) : Machine → Machine → Prop where
  | nil (m) : Run v m m
  | cons {m m' m'' a} : Step m a m' → Foreign m v a → Run v m' m'' → Run v m m''

/-- **(M) (D) Isolation.** Whatever bricks without a channel to `v` do, on their
    cores or through their devices, and whichever other bricks start and stop,
    `v` reaches the same frames with the same content. Time is not in this. Read from
    the acting side this is integrity, from the observing side confidentiality. -/
def Isolation : Prop :=
  ∀ (v : BrickId) (m m' : Machine), WF m → Run v m m' → WF m' ∧ SameView v m m'

/-- An action of someone other than `v`: a brick `v` has a channel with counts too. -/
def ByOthers (m : Machine) (v : BrickId) : Action → Prop
  | .cpu u _ _ => u ≠ v
  | .device d _ _ => m.dev d ≠ some v
  | .start r => r.isNew v = false
  | .stop u _ => u ≠ v
  | .place _ _ => True

/-- **(M) (D) Private memory.** Also a brick that `v` has a channel with cannot touch
    what is `v`'s alone: it stays `v`'s, mapped as it was, with the same content. -/
def PrivateKept : Prop :=
  ∀ (m m' : Machine) (a : Action) (v : BrickId) (f : Frame), WF m → Step m a m' →
    ByOthers m v a → m.owner f = .brick v →
    m'.owner f = .brick v ∧ m'.maps v f = m.maps v f ∧ m'.mem f = m.mem f

/-- **(D) Devices stay.** Nobody else can take a device from `v` while it runs, or
    change what that device reaches. -/
def DevicesKept : Prop :=
  ∀ (m m' : Machine) (a : Action) (v : BrickId) (d : DevId), Step m a m' →
    ByOthers m v a → m.dev d = some v →
    m'.dev d = some v ∧ ∀ f, m'.dma d f = m.dma d f

/-- **The rules are kept.** No step of anyone breaks them, so the claims hold from the
    first start on. -/
def RulesKept : Prop :=
  ∀ (m m' : Machine) (a : Action), WF m → Step m a m' → WF m'

/-- **(R) No residue.** A new brick starts with its program and nothing else: all it
    memory it can reach holds what its plan names, except a channel it joins, whose
    other end `v` is running. What is in that channel can come from every brick that
    had one of its two names since it was last wiped. -/
def NoResidue : Prop :=
  ∀ (m : Machine) (r : Request) (u : BrickId) (f : Frame), WF m → Admit m r →
    r.isNew u = true → (start m r).maps u f = true →
    (start m r).mem f = r.image f ∨
      ∃ v, m.maps v f = true ∧ (m.owner f = .chan u v ∨ m.owner f = .chan v u)

/-- **(C) A channel outlives one end.** When `u` stops, a channel that `v` still
    uses stays a channel between the same two names, with the same content. -/
def ChannelSurvives : Prop :=
  ∀ (m : Machine) (u v : BrickId) (left : Frame → Bool) (f : Frame), u ≠ v → m.maps v f = true →
    (m.owner f = .chan u v ∨ m.owner f = .chan v u) →
    (stop m u left).owner f = m.owner f ∧ (stop m u left).maps v f = true ∧
      (stop m u left).mem f = m.mem f

/-- **(C) Only the missing end joins.** A new brick that joins a channel carries the
    name of one end, and the other end is running. -/
def OnlyMissingEndJoins : Prop :=
  ∀ (m : Machine) (r : Request) (u : BrickId) (f : Frame), WF m → Admit m r →
    r.isNew u = true → r.joins f = true → (start m r).maps u f = true →
    ∃ v, v ≠ u ∧ m.maps v f = true ∧ (m.owner f = .chan u v ∨ m.owner f = .chan v u)

/-- **(E) Fixed envelope.** No step gives a running brick a frame it did not have. -/
def EnvelopeNeverGrows : Prop :=
  ∀ (m m' : Machine) (a : Action) (u : BrickId) (f : Frame), Step m a m' →
    (∃ g, m.maps u g = true) → m'.maps u f = true → m.maps u f = true

end Wall
