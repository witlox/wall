/-
  What `crates/region/src/page_kernel.rs` has to decide (`I-E4`, `I-E5`, and for
  the addresses that the brick sees `I-M7`): may this range of memory be given to
  a brick?

  * `range_usable`: a yes means that the range is made of whole pages, lies inside
    one stretch of memory that the firmware calls usable, and can be mapped page
    by page where the brick wants to see it. A no means that one of these fails.

  The caller tries each usable stretch `[from, to)` in turn. Whether two ranges
  overlap is not decided here but by `regions_disjoint`.
-/
module
prelude
public import Init.Data.Nat.Lemmas
public import Trusted.MirSemantics

@[expose] public section

namespace Spec

open Trusted.MirAst Trusted.MirSemantics

def idUsable : String := "rust-path-v1::range_usable"

/-- The brick sees the memory `[base, base + len)` of the machine at `start`. The
    firmware calls `[low, high)` usable. -/
structure Usable (base len start low high : Nat) : Prop where
  some : 0 < len
  whole : base % 4096 = 0 ∧ len % 4096 = 0 ∧ start % 4096 = 0
  inside : low ≤ base ∧ base + len ≤ high
  /-- An entry in a page table can hold no address from 2 ^ 52 on. -/
  reaches : base + len ≤ 4503599627370496
  /-- Four levels of page tables can name no address from 2 ^ 48 on. -/
  seen : start + len ≤ 281474976710656

def SatisfiesUsable (base len start low high : Nat) (ok : Bool) : Prop :=
  ok = true ↔ Usable base len start low high

/-- All arguments are `u64`. -/
noncomputable def UsableContract (p : Program) : Prop :=
  ∃ (defId : DefId) (body : Body),
    Trusted.MirSemantics.getElem? p.bodies defId = some body ∧
    body.identity = idUsable ∧
    ∀ (args : List Val),
      ValidEntryArgs body args →
      match args with
      | [.scalar ⟨.i64, false, base⟩, .scalar ⟨.i64, false, len⟩, .scalar ⟨.i64, false, start⟩,
          .scalar ⟨.i64, false, low⟩, .scalar ⟨.i64, false, high⟩] =>
        let q : Query := { args := args }
        let ep := entryProgForBody p defId
        WellFormed ep q ∧ (¬ Diverges ep q) ∧
        ∃ ok : Bool,
          SatisfiesUsable base.toNat len.toNat start.toNat low.toNat high.toNat ok ∧
          Behavior ep q (.returned ⟨.bool ok, ⟨[]⟩⟩) ∧
          SatisfiesPost ep q (fun out => out = .returned ⟨.bool ok, ⟨[]⟩⟩)
      | _ => False

noncomputable def property (p : Program) : Prop :=
  UsableContract p

noncomputable def specs : Specs := ⟨fun _ _ => True, property⟩

end Spec

end
