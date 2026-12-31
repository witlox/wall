/-
  What `crates/wall/src/kernel.rs` has to decide about plans and bricks.

  * `plan_counts` (`I-S4`, `I-S17`): may a plan with this number be accepted now?
  * `brick_ends` (`I-S9`): a new plan is in force. Does this running brick end?
  * `brick_starts` (`I-S9`, `I-S6`): and does this brick start?

  The last two are asked once for every name in the old or the new plan. A brick
  that the new plan names differently ends and starts: it is a new brick with an
  old name. A brick that ended by itself and is named unchanged stays down, and
  only the control brick comes back.
-/
module
prelude
public import Init.Data.Nat.Lemmas
public import Trusted.MirSemantics

@[expose] public section

namespace Spec

open Trusted.MirAst Trusted.MirSemantics

def idCounts : String := "rust-path-v1::plan_counts"
def idEnds : String := "rust-path-v1::brick_ends"
def idStarts : String := "rust-path-v1::brick_starts"

/-- `last` is the number of the last accepted plan. `same` says that this plan has
    its digest too. `again` says that the last plan itself is allowed: at boot, and
    when the control brick has to come back. `ours` says that `last` was counted for the
    plan key that this monitor carries. If it was not, the number says nothing, and the
    plan needs the signatures of `both` keys. Counting then starts here. -/
def SatisfiesCounts (number last : Nat) (same again ours both ok : Bool) : Prop :=
  ok = true ↔
    (ours = true ∧ (last < number ∨ (number = last ∧ same = true ∧ again = true))) ∨
    (ours = false ∧ both = true)

/-- `named`: the new plan has a brick with this name. `same`: the plan in force has it
    too, and nothing about it differs. At boot no plan is in force. -/
def SatisfiesEnds (runs named same ok : Bool) : Prop :=
  ok = true ↔ (runs = true ∧ ¬ (named = true ∧ same = true))

/-- `control`: it is the control brick of the new plan. -/
def SatisfiesStarts (runs named same control ok : Bool) : Prop :=
  ok = true ↔ (named = true ∧ (same = false ∨ (control = true ∧ runs = false)))

/-- The numbers are `u64`. -/
noncomputable def CountsContract (p : Program) : Prop :=
  ∃ (defId : DefId) (body : Body),
    Trusted.MirSemantics.getElem? p.bodies defId = some body ∧
    body.identity = idCounts ∧
    ∀ (args : List Val),
      ValidEntryArgs body args →
      match args with
      | [.scalar ⟨.i64, false, number⟩, .scalar ⟨.i64, false, last⟩, .bool same, .bool again, .bool ours,
          .bool both] =>
        let q : Query := { args := args }
        let ep := entryProgForBody p defId
        WellFormed ep q ∧ (¬ Diverges ep q) ∧
        ∃ ok : Bool,
          SatisfiesCounts number.toNat last.toNat same again ours both ok ∧
          Behavior ep q (.returned ⟨.bool ok, ⟨[]⟩⟩) ∧
          SatisfiesPost ep q (fun out => out = .returned ⟨.bool ok, ⟨[]⟩⟩)
      | _ => False

noncomputable def EndsContract (p : Program) : Prop :=
  ∃ (defId : DefId) (body : Body),
    Trusted.MirSemantics.getElem? p.bodies defId = some body ∧
    body.identity = idEnds ∧
    ∀ (args : List Val),
      ValidEntryArgs body args →
      match args with
      | [.bool runs, .bool named, .bool same] =>
        let q : Query := { args := args }
        let ep := entryProgForBody p defId
        WellFormed ep q ∧ (¬ Diverges ep q) ∧
        ∃ ok : Bool,
          SatisfiesEnds runs named same ok ∧
          Behavior ep q (.returned ⟨.bool ok, ⟨[]⟩⟩) ∧
          SatisfiesPost ep q (fun out => out = .returned ⟨.bool ok, ⟨[]⟩⟩)
      | _ => False

noncomputable def StartsContract (p : Program) : Prop :=
  ∃ (defId : DefId) (body : Body),
    Trusted.MirSemantics.getElem? p.bodies defId = some body ∧
    body.identity = idStarts ∧
    ∀ (args : List Val),
      ValidEntryArgs body args →
      match args with
      | [.bool runs, .bool named, .bool same, .bool control] =>
        let q : Query := { args := args }
        let ep := entryProgForBody p defId
        WellFormed ep q ∧ (¬ Diverges ep q) ∧
        ∃ ok : Bool,
          SatisfiesStarts runs named same control ok ∧
          Behavior ep q (.returned ⟨.bool ok, ⟨[]⟩⟩) ∧
          SatisfiesPost ep q (fun out => out = .returned ⟨.bool ok, ⟨[]⟩⟩)
      | _ => False

noncomputable def property (p : Program) : Prop :=
  CountsContract p ∧ EndsContract p ∧ StartsContract p

noncomputable def specs : Specs := ⟨fun _ _ => True, property⟩

end Spec

end
