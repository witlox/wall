/-
  What `crates/region/src/kernel.rs` has to decide (`I-E1`, `I-M2`), said about
  addresses as plain numbers and without repeating how the code does it.

  * `region_fits`: the range is not empty and ends at or below the limit.
  * `regions_disjoint`: a yes means that no address lies in both ranges. A no
    for two ranges that are not empty means that some address does, so the
    check does not refuse good plans either.
-/
module
prelude
public import Init.Data.Nat.Lemmas
public import Trusted.MirSemantics

@[expose] public section

namespace Spec

open Trusted.MirAst Trusted.MirSemantics

def idFits : String := "rust-path-v1::region_fits"
def idDisjoint : String := "rust-path-v1::regions_disjoint"

def SatisfiesFits (base len limit : Nat) (ok : Bool) : Prop :=
  ok = true ↔ (0 < len ∧ base + len ≤ limit)

/-- Some address lies in both `[a, a + aLen)` and `[b, b + bLen)`. -/
def Common (a aLen b bLen : Nat) : Prop :=
  ∃ x, (a ≤ x ∧ x < a + aLen) ∧ (b ≤ x ∧ x < b + bLen)

def SatisfiesDisjoint (a aLen b bLen : Nat) (ok : Bool) : Prop :=
  (ok = true → ¬ Common a aLen b bLen) ∧
  (ok = false → 0 < aLen → 0 < bLen → Common a aLen b bLen)

noncomputable def FitsContract (p : Program) : Prop :=
  ∃ (defId : DefId) (body : Body),
    Trusted.MirSemantics.getElem? p.bodies defId = some body ∧
    body.identity = idFits ∧
    ∀ (args : List Val),
      ValidEntryArgs body args →
      match args with
      | [.scalar sBase, .scalar sLen, .scalar sLimit] =>
        let q : Query := { args := args }
        let ep := entryProgForBody p defId
        WellFormed ep q ∧ (¬ Diverges ep q) ∧
        ∃ ok : Bool,
          SatisfiesFits sBase.bits.toNat sLen.bits.toNat sLimit.bits.toNat ok ∧
          Behavior ep q (.returned ⟨.bool ok, ⟨[]⟩⟩) ∧
          SatisfiesPost ep q (fun out => out = .returned ⟨.bool ok, ⟨[]⟩⟩)
      | _ => False

noncomputable def DisjointContract (p : Program) : Prop :=
  ∃ (defId : DefId) (body : Body),
    Trusted.MirSemantics.getElem? p.bodies defId = some body ∧
    body.identity = idDisjoint ∧
    ∀ (args : List Val),
      ValidEntryArgs body args →
      match args with
      | [.scalar sA, .scalar sALen, .scalar sB, .scalar sBLen] =>
        let q : Query := { args := args }
        let ep := entryProgForBody p defId
        WellFormed ep q ∧ (¬ Diverges ep q) ∧
        ∃ ok : Bool,
          SatisfiesDisjoint sA.bits.toNat sALen.bits.toNat sB.bits.toNat sBLen.bits.toNat ok ∧
          Behavior ep q (.returned ⟨.bool ok, ⟨[]⟩⟩) ∧
          SatisfiesPost ep q (fun out => out = .returned ⟨.bool ok, ⟨[]⟩⟩)
      | _ => False

noncomputable def property (p : Program) : Prop :=
  FitsContract p ∧ DisjointContract p

noncomputable def specs : Specs := ⟨fun _ _ => True, property⟩

end Spec

end
