/-
  What `crates/tables/src/kernel.rs` has to decide (`I-M1`, `I-M4`): the words
  that the monitor writes into the page tables of a brick. The CPU walks these
  tables for the brick, and the IOMMU walks the same ones for its devices.

  * `leaf`: the word that maps one page of a memory region.
  * `link`: the word that points to the next lower table.

  Both return 0, which maps nothing, when a rule below does not hold. For each
  input there is exactly one right answer.

  What the words do not settle is up to the caller. A word does not say in which
  table it stands, so it has to go into a table of the level it was made for, and
  `area` has to be the memory that holds this brick's tables of the level below
  (`I-M5`). The hardware has to start at the brick's table of level 4 and to walk
  four levels (`I-M6`, `I-D7`). A 0 for a page of a region has to stop the start
  of the brick (`I-M7`).
-/
module
prelude
public import Init.Data.Nat.Lemmas
public import Trusted.MirSemantics

@[expose] public section

namespace Spec

open Trusted.MirAst Trusted.MirSemantics

def idLeaf : String := "rust-path-v1::leaf"
def idLink : String := "rust-path-v1::link"

/-- What one word maps: 4 KB in a table of level 1, 2 MB in one of level 2. -/
def pageSize : Nat → Nat
  | 1 => 4096
  | _ => 2097152

/-- Addresses in a word end here. -/
def reach : Nat := 4503599627370496 -- 2 ^ 52

/-- Present, writable and open to the brick (bits 0, 1, 2), readable and writable
    for its devices (bits 61, 62), and marked as used (bit 5). The CPU would set
    that last bit itself, and then the table would hold a word we did not write. -/
def always : Nat := 0x6000000000000027

/-- A page is also marked as written to (bit 6), for the same reason, and devices
    may not go past the caches of the CPU (bit 60). A 2 MB page needs bit 7 too. -/
def leafBits : Nat → Nat
  | 1 => always + 0x1000000000000040
  | _ => always + 0x10000000000000C0

/-- The IOMMU finds the level of the next table in bits 9 to 11. -/
def linkBits : Nat → Nat
  | 2 => always + 1 * 512
  | 3 => always + 2 * 512
  | _ => always + 3 * 512

/-- The page at `guest`, as the brick sees it, is the page at `host` in the machine.
    The brick sees the region `[base, base + len)` at `[start, start + len)`. -/
structure Page (level guest start len base host : Nat) : Prop where
  known : level = 1 ∨ level = 2
  whole : guest % pageSize level = 0 ∧ host % pageSize level = 0
  inside : start ≤ guest ∧ guest + pageSize level ≤ start + len
  place : host + start = base + guest
  reaches : host + pageSize level ≤ reach

/-- `table` is one whole table in `[area, area + areaLen)`. -/
structure Table (level table area areaLen : Nat) : Prop where
  known : level = 2 ∨ level = 3 ∨ level = 4
  whole : table % 4096 = 0
  inside : area ≤ table ∧ table + 4096 ≤ area + areaLen
  reaches : table + 4096 ≤ reach

def SatisfiesLeaf (level guest start len base word : Nat) : Prop :=
  (∃ host, Page level guest start len base host ∧ word = host + leafBits level) ∨
  (word = 0 ∧ ¬ ∃ host, Page level guest start len base host)

def SatisfiesLink (level table area areaLen word : Nat) : Prop :=
  (Table level table area areaLen ∧ word = table + linkBits level) ∨
  (word = 0 ∧ ¬ Table level table area areaLen)

/-- All arguments and the result are `u64`. -/
noncomputable def LeafContract (p : Program) : Prop :=
  ∃ (defId : DefId) (body : Body),
    Trusted.MirSemantics.getElem? p.bodies defId = some body ∧
    body.identity = idLeaf ∧
    ∀ (args : List Val),
      ValidEntryArgs body args →
      match args with
      | [.scalar ⟨.i64, false, level⟩, .scalar ⟨.i64, false, guest⟩, .scalar ⟨.i64, false, start⟩,
          .scalar ⟨.i64, false, len⟩, .scalar ⟨.i64, false, base⟩] =>
        let q : Query := { args := args }
        let ep := entryProgForBody p defId
        WellFormed ep q ∧ (¬ Diverges ep q) ∧
        ∃ word : BitVec 128,
          SatisfiesLeaf level.toNat guest.toNat start.toNat len.toNat base.toNat word.toNat ∧
          Behavior ep q (.returned ⟨.scalar ⟨.i64, false, word⟩, ⟨[]⟩⟩) ∧
          SatisfiesPost ep q (fun out => out = .returned ⟨.scalar ⟨.i64, false, word⟩, ⟨[]⟩⟩)
      | _ => False

noncomputable def LinkContract (p : Program) : Prop :=
  ∃ (defId : DefId) (body : Body),
    Trusted.MirSemantics.getElem? p.bodies defId = some body ∧
    body.identity = idLink ∧
    ∀ (args : List Val),
      ValidEntryArgs body args →
      match args with
      | [.scalar ⟨.i64, false, level⟩, .scalar ⟨.i64, false, table⟩, .scalar ⟨.i64, false, area⟩,
          .scalar ⟨.i64, false, areaLen⟩] =>
        let q : Query := { args := args }
        let ep := entryProgForBody p defId
        WellFormed ep q ∧ (¬ Diverges ep q) ∧
        ∃ word : BitVec 128,
          SatisfiesLink level.toNat table.toNat area.toNat areaLen.toNat word.toNat ∧
          Behavior ep q (.returned ⟨.scalar ⟨.i64, false, word⟩, ⟨[]⟩⟩) ∧
          SatisfiesPost ep q (fun out => out = .returned ⟨.scalar ⟨.i64, false, word⟩, ⟨[]⟩⟩)
      | _ => False

noncomputable def property (p : Program) : Prop :=
  LeafContract p ∧ LinkContract p

noncomputable def specs : Specs := ⟨fun _ _ => True, property⟩

end Spec

end
