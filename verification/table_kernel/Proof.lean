/-
  Proof that the compiled bodies of `crates/tables/src/kernel.rs` meet
  `Spec.lean`. Anneal turns each body into a tree of comparisons. For every way
  through that tree, the proof shows that its answer is the one the spec wants.
-/
module
prelude
import Init.Data.Nat.Lemmas
import Init.Data.Int.Order
import Spec
public import Expected
import Anneal.MirWp
import Anneal.MirSymExec.SymTree
import Anneal.NatBitwise

namespace Proof

open Trusted.MirAst Trusted.MirSemantics
open Anneal.MirWp Anneal.MirTotal Anneal.MirSymExec Anneal.MirSymExecCall Anneal.MirSymExec.SymTree

/-! ## What compiled expressions are worth in plain numbers -/

/-- `s` is a `u64` with the value `n`. -/
private def Is (env : SymEnv) (s : SymScalar) (n : Nat) : Prop :=
  s.eval env = ⟨.i64, false, BitVec.ofNat 128 n⟩ ∧ n < intWidthModulus .i64

private theorem toNat_ofNat {n : Nat} (h : n < intWidthModulus .i64) :
    (BitVec.ofNat 128 n).toNat = n :=
  Nat.mod_eq_of_lt (Nat.lt_trans h (by decide))

private theorem ofNat_toNat (b : BitVec 128) : BitVec.ofNat 128 b.toNat = b :=
  bitVec_eq_of_toNat_eq (Nat.mod_eq_of_lt b.isLt)

private theorem lt_of_trunc {b : BitVec 128} (h : truncateBits .i64 b = b) :
    b.toNat < intWidthModulus .i64 := by
  rw [← h, toNat_truncateBits]
  exact Nat.mod_lt _ (intWidth_modulus_pos .i64)

private theorem trunc_ofNat {n : Nat} (h : n < intWidthModulus .i64) :
    truncateBits .i64 (BitVec.ofNat 128 n) = BitVec.ofNat 128 n :=
  truncateBits_of_toNat_lt (by rw [toNat_ofNat h]; exact h)

private theorem is_var {env : SymEnv} {id : Nat} {b : BitVec 128}
    (hEnv : env id = .scalar ⟨.i64, false, b⟩) (hTr : truncateBits .i64 b = b) :
    Is env (.var id .i64 false) b.toNat := by
  refine ⟨?_, lt_of_trunc hTr⟩
  dsimp only [SymScalar.eval]
  rw [hEnv]
  dsimp only
  rw [truncateBitsComp_eq, hTr, ofNat_toNat]

private theorem is_lit {env : SymEnv} (n : Nat) (h : n < intWidthModulus .i64) :
    Is env (.lit ⟨.i64, false, BitVec.ofNat 128 n⟩) n := by
  refine ⟨?_, h⟩
  dsimp only [SymScalar.eval]
  rw [truncateBitsComp_eq, trunc_ofNat h]

private theorem is_sub {env : SymEnv} {l r : SymScalar} {a b : Nat}
    (hl : Is env l a) (hr : Is env r b) (hle : b ≤ a) :
    Is env (.binOp .sub l r) (a - b) := by
  refine ⟨?_, Nat.lt_of_le_of_lt (Nat.sub_le _ _) hl.2⟩
  dsimp only [SymScalar.eval]
  rw [hl.1, hr.1, evalBinOpComp_eq, evalBinOp_sub_unsigned_eq .i64
    (by rw [toNat_ofNat hl.2]; exact hl.2) (by rw [toNat_ofNat hr.2]; exact hr.2),
    toNat_ofNat hl.2, toNat_ofNat hr.2]
  dsimp only
  have e : a + (intWidthModulus .i64 - b) = (a - b) + intWidthModulus .i64 := by
    rw [← Nat.add_sub_assoc (Nat.le_of_lt hr.2), Nat.sub_add_comm hle]
  have m : Nat.mod (a + (intWidthModulus .i64 - b)) (intWidthModulus .i64) = a - b := by
    change (a + (intWidthModulus .i64 - b)) % intWidthModulus .i64 = a - b
    rw [e, Nat.add_mod_right, Nat.mod_eq_of_lt (Nat.lt_of_le_of_lt (Nat.sub_le _ _) hl.2)]
  rw [m]

private theorem is_add {env : SymEnv} {l r : SymScalar} {a b : Nat}
    (hl : Is env l a) (hr : Is env r b) (hlt : a + b < intWidthModulus .i64) :
    Is env (.binOp .add l r) (a + b) := by
  refine ⟨?_, hlt⟩
  dsimp only [SymScalar.eval]
  rw [hl.1, hr.1, evalBinOpComp_eq, evalBinOp_add_unsigned_eq .i64
    (by rw [toNat_ofNat hl.2]; exact hl.2) (by rw [toNat_ofNat hr.2]; exact hr.2),
    toNat_ofNat hl.2, toNat_ofNat hr.2]
  dsimp only
  have m : Nat.mod (a + b) (intWidthModulus .i64) = a + b := Nat.mod_eq_of_lt hlt
  rw [m]

/-- Keeping the lowest `k` bits is the remainder after division by `2 ^ k`. -/
private theorem is_mask {env : SymEnv} {l r : SymScalar} {a : Nat} (k : Nat)
    (hl : Is env l a) (hr : Is env r (Nat.pow 2 k - 1)) :
    Is env (.binOp .bitAnd l r) (a % Nat.pow 2 k) := by
  have hlt : a % Nat.pow 2 k < intWidthModulus .i64 :=
    Nat.lt_of_le_of_lt (Nat.mod_le _ _) hl.2
  refine ⟨?_, hlt⟩
  dsimp only [SymScalar.eval]
  rw [hl.1, hr.1, evalBinOpComp_eq, evalBinOp_bitAnd_eq .i64 false _ _
    (by rw [toNat_ofNat hl.2]; exact hl.2) (by rw [toNat_ofNat hr.2]; exact hr.2),
    toNat_ofNat hl.2, toNat_ofNat hr.2, Anneal.NatBitwise.land_two_pow_sub_one_eq_mod]
  dsimp only
  exact congrArg _ (trunc_ofNat hlt)

private theorem decode {n : Nat} (h : n < intWidthModulus .i64) :
    decodeScalar ⟨.i64, false, BitVec.ofNat 128 n⟩ = Int.ofNat n := by
  rw [decodeScalar_unsigned_of_lt (by rw [toNat_ofNat h]; exact h), toNat_ofNat h]

private theorem cmp_lt {env : SymEnv} {l r : SymScalar} {a b : Nat} (hl : Is env l a)
    (hr : Is env r b) : (SymBool.cmp .lt l r).eval env = decide (a < b) := by
  dsimp only [SymBool.eval]
  rw [hl.1, hr.1, evalBinOpComp_eq, (evalBinOp_cmp_eq .i64 false _ _).2.2.1,
    decode hl.2, decode hr.2]
  dsimp only
  cases h : decide (a < b) with
  | true => exact decide_eq_true (Int.ofNat_lt.mpr (of_decide_eq_true h))
  | false => exact decide_eq_false (fun g => of_decide_eq_false h (Int.ofNat_lt.mp g))

private theorem beq_ofNat (a b : Nat) : (Int.ofNat a == Int.ofNat b) = decide (a = b) := by
  cases h : decide (a = b) with
  | true => exact int_beq_iff_eq.mpr (congrArg Int.ofNat (of_decide_eq_true h))
  | false =>
    cases g : (Int.ofNat a == Int.ofNat b) with
    | false => rfl
    | true => exact absurd (Int.ofNat.inj (int_beq_iff_eq.mp g)) (of_decide_eq_false h)

private theorem cmp_eq {env : SymEnv} {l r : SymScalar} {a b : Nat} (hl : Is env l a)
    (hr : Is env r b) : (SymBool.cmp .eq l r).eval env = decide (a = b) := by
  dsimp only [SymBool.eval]
  rw [hl.1, hr.1, evalBinOpComp_eq, (evalBinOp_cmp_eq .i64 false _ _).1,
    decode hl.2, decode hr.2]
  exact beq_ofNat a b

private theorem cmp_ne {env : SymEnv} {l r : SymScalar} {a b : Nat} (hl : Is env l a)
    (hr : Is env r b) : (SymBool.cmp .ne l r).eval env = !decide (a = b) := by
  dsimp only [SymBool.eval]
  rw [hl.1, hr.1, evalBinOpComp_eq, (evalBinOp_cmp_eq .i64 false _ _).2.1,
    decode hl.2, decode hr.2]
  exact congrArg not (beq_ofNat a b)

private theorem no {p : Prop} [Decidable p] {b : Bool} (e : b = decide p) (h : b = false) : ¬ p :=
  of_decide_eq_false (e ▸ h)

private theorem yes {p : Prop} [Decidable p] {b : Bool} (e : b = decide p) (h : b = true) : p :=
  of_decide_eq_true (e ▸ h)

/-- Not different from: equal. -/
private theorem same {p : Prop} [Decidable p] {b : Bool} (e : b = !decide p) (h : b = false) : p := by
  cases g : decide p with
  | true => exact of_decide_eq_true g
  | false => rw [e, g] at h; cases h

private theorem differs {p : Prop} [Decidable p] {b : Bool} (e : b = !decide p) (h : b = true) :
    ¬ p := by
  cases g : decide p with
  | false => exact of_decide_eq_false g
  | true => rw [e, g] at h; cases h

/-! ## The arithmetic, free of any compiled code -/

/-- `size` bytes at `a + x` are inside `len` bytes at `a`. -/
private theorem inside_of {a b len size : Nat} (hab : a ≤ b) (hs : size ≤ len)
    (h : ¬ len - size < b - a) : b + size ≤ a + len := by
  have h1 : b - a + size ≤ len := by
    have := Nat.add_le_add_right (Nat.le_of_not_lt h) size
    rwa [Nat.sub_add_cancel hs] at this
  have h2 := Nat.add_le_add_left h1 a
  rwa [← Nat.add_assoc, Nat.add_sub_of_le hab] at h2

private theorem size_le {a b len size : Nat} (hab : a ≤ b) (h : b + size ≤ a + len) : size ≤ len :=
  Nat.le_of_add_le_add_left (Nat.le_trans (Nat.add_le_add_right hab size) h)

private theorem offset_le {a b len size : Nat} (hab : a ≤ b) (h : b + size ≤ a + len) :
    ¬ len - size < b - a := by
  refine Nat.not_lt.mpr (Nat.le_sub_of_add_le (Nat.le_of_add_le_add_left (a := a) ?_))
  rwa [← Nat.add_assoc, Nat.add_sub_of_le hab]

private instance (level table area areaLen : Nat) :
    Decidable (Spec.Table level table area areaLen) :=
  decidable_of_iff
    ((level = 2 ∨ level = 3 ∨ level = 4) ∧ table % 4096 = 0 ∧
      (area ≤ table ∧ table + 4096 ≤ area + areaLen) ∧ table + 4096 ≤ Spec.reach)
    ⟨fun h => ⟨h.1, h.2.1, h.2.2.1, h.2.2.2⟩, fun h => ⟨h.known, h.whole, h.inside, h.reaches⟩⟩

private instance (level guest start len base host : Nat) :
    Decidable (Spec.Page level guest start len base host) :=
  decidable_of_iff
    ((level = 1 ∨ level = 2) ∧ (guest % Spec.pageSize level = 0 ∧ host % Spec.pageSize level = 0) ∧
      (start ≤ guest ∧ guest + Spec.pageSize level ≤ start + len) ∧ host + start = base + guest ∧
      host + Spec.pageSize level ≤ Spec.reach)
    ⟨fun h => ⟨h.1, h.2.1, h.2.2.1, h.2.2.2.1, h.2.2.2.2⟩,
     fun h => ⟨h.known, h.whole, h.inside, h.place, h.reaches⟩⟩

/-- The one place a page can be. -/
private theorem host_eq {level guest start len base host : Nat}
    (h : Spec.Page level guest start len base host) : host = base + (guest - start) := by
  rw [← Nat.add_sub_assoc h.inside.1, ← h.place, Nat.add_sub_cancel]

private def linkWord (level table area areaLen : Nat) : Nat :=
  if Spec.Table level table area areaLen then table + Spec.linkBits level else 0

private def leafWord (level guest start len base : Nat) : Nat :=
  if Spec.Page level guest start len base (base + (guest - start))
  then base + (guest - start) + Spec.leafBits level else 0

private theorem linkWord_ok (level table area areaLen : Nat) :
    Spec.SatisfiesLink level table area areaLen (linkWord level table area areaLen) := by
  unfold linkWord
  cases Decidable.em (Spec.Table level table area areaLen) with
  | inl h => rw [ite_eq_left h]; exact .inl ⟨h, rfl⟩
  | inr h => rw [ite_eq_right h]; exact .inr ⟨rfl, h⟩

private theorem leafWord_ok (level guest start len base : Nat) :
    Spec.SatisfiesLeaf level guest start len base (leafWord level guest start len base) := by
  unfold leafWord
  cases Decidable.em (Spec.Page level guest start len base (base + (guest - start))) with
  | inl h => rw [ite_eq_left h]; exact .inl ⟨_, h, rfl⟩
  | inr h => rw [ite_eq_right h]; exact .inr ⟨rfl, fun ⟨_, g⟩ => h (host_eq g ▸ g)⟩

private theorem word_lt {n bits : Nat} (h : n < 4503599627370496) (hb : bits ≤ 0x70000000000000E7) :
    n + bits < intWidthModulus .i64 :=
  Nat.lt_of_lt_of_le (Nat.add_lt_add_of_lt_of_le h hb) (by decide)

/-- Below the end of what a word can hold, with room for the page itself. -/
private theorem below {n size : Nat} (hs : 0 < size) (h : n + size ≤ Spec.reach) :
    n < 4503599627370496 :=
  Nat.lt_of_lt_of_le (Nat.lt_add_of_pos_right hs) h

/-! ## Leaves of the tree -/

private abbrev word (n : Nat) : Val := .scalar ⟨.i64, false, BitVec.ofNat 128 n⟩

private theorem ret_link {env : SymEnv} {s : SymScalar} {level table area areaLen : Nat}
    (h : Spec.Table level table area areaLen) (hs : Is env s (table + Spec.linkBits level)) :
    condsHold env [] = true ∧ (SymVal.scalar s).eval env = word (linkWord level table area areaLen) := by
  refine ⟨rfl, ?_⟩
  rw [linkWord, ite_eq_left h]
  exact congrArg Val.scalar hs.1

private theorem zero_link {env : SymEnv} {level table area areaLen : Nat}
    (h : ¬ Spec.Table level table area areaLen) :
    condsHold env [] = true ∧
      (SymVal.conc (word 0)).eval env = word (linkWord level table area areaLen) := by
  refine ⟨rfl, ?_⟩
  rw [linkWord, ite_eq_right h]
  rfl

private theorem ret_leaf {env : SymEnv} {s : SymScalar} {level guest start len base : Nat}
    (h : Spec.Page level guest start len base (base + (guest - start)))
    (hs : Is env s (base + (guest - start) + Spec.leafBits level)) :
    condsHold env [] = true ∧
      (SymVal.scalar s).eval env = word (leafWord level guest start len base) := by
  refine ⟨rfl, ?_⟩
  rw [leafWord, ite_eq_left h]
  exact congrArg Val.scalar hs.1

private theorem zero_leaf {env : SymEnv} {level guest start len base : Nat}
    (h : ¬ Spec.Page level guest start len base (base + (guest - start))) :
    condsHold env [] = true ∧
      (SymVal.conc (word 0)).eval env = word (leafWord level guest start len base) := by
  refine ⟨rfl, ?_⟩
  rw [leafWord, ite_eq_right h]
  rfl

/-! ## `leaf` (`body_0`) -/

/-- All that differs between the two page sizes. `top` is the last place where a
    page of `size` bytes still fits into a word. -/
private structure Size (level size mask bits top k : Nat) : Prop where
  page : Spec.pageSize level = size
  marks : Spec.leafBits level = bits
  known : level = 1 ∨ level = 2
  power : size = Nat.pow 2 k
  mask : mask = Nat.pow 2 k - 1
  ends : top + size = Spec.reach
  small : size < intWidthModulus .i64
  fits : bits ≤ 0x70000000000000E7

private abbrev lit (n : Nat) : SymScalar := .lit ⟨.i64, false, BitVec.ofNat 128 n⟩

/-- What `leaf` does for one page size, as Anneal reads it from the compiled code. -/
private def levelTree (g s l b : SymScalar) (size mask bits top : Nat) : SymPathTree :=
  let off : SymScalar := .binOp .sub g s
  let zero : SymPathTree := .ret (.conc (word 0)) []
  .splitBool (.cmp .lt g s)
    (.splitBool (.cmp .lt l (lit size))
      (.splitBool (.cmp .lt (.binOp .sub l (lit size)) off)
        (.splitBool (.cmp .lt (lit top) b)
          (.splitBool (.cmp .lt (.binOp .sub (lit top) b) off)
            (.splitBool (.cmp .ne (.binOp .bitAnd g (lit mask)) (lit 0))
              (.splitBool (.cmp .ne (.binOp .bitAnd (.binOp .add b off) (lit mask)) (lit 0))
                (.ret (.scalar (.binOp .add (.binOp .add b off) (lit bits))) [])
                zero)
              zero)
            zero)
          zero)
        zero)
      zero)
    zero

private theorem leaf_level {p : Program} {env : SymEnv} {g s l b : SymScalar}
    {level guest start len base size mask bits top k : Nat} (z : Size level size mask bits top k)
    (hg : Is env g guest) (hs : Is env s start) (hl : Is env l len) (hb : Is env b base) :
    SymTreeHolds p env (fun v => v = word (leafWord level guest start len base))
      (levelTree g s l b size mask bits top) := by
  dsimp only [levelTree, SymTreeHolds]
  have pos : 0 < size := by rw [z.power]; exact Nat.pow_pos (by decide)
  have hsize : Is env (lit size) size := is_lit size z.small
  have hmask : Is env (lit mask) (Nat.pow 2 k - 1) := by
    rw [z.mask, ← z.power]; exact is_lit _ (Nat.lt_of_le_of_lt (Nat.sub_le _ _) z.small)
  have htop : Is env (lit top) top :=
    is_lit top (Nat.lt_of_le_of_lt (Nat.le_add_right top size) (z.ends ▸ by decide))
  have h0 : Is env (lit 0) 0 := is_lit 0 (by decide)
  refine ⟨fun h1 => ?_, fun h1 => zero_leaf fun q => Nat.not_lt.mpr q.inside.1 (yes (cmp_lt hg hs) h1)⟩
  have h1 := Nat.le_of_not_lt (no (cmp_lt hg hs) h1)
  have hoff := is_sub hg hs h1
  refine ⟨fun h2 => ?_, fun h2 => zero_leaf fun q =>
    Nat.not_lt.mpr (size_le h1 (z.page ▸ q.inside.2)) (yes (cmp_lt hl hsize) h2)⟩
  have h2 := Nat.le_of_not_lt (no (cmp_lt hl hsize) h2)
  have c3 := cmp_lt (is_sub hl hsize h2) hoff
  refine ⟨fun h3 => ?_, fun h3 => zero_leaf fun q =>
    offset_le h1 (z.page ▸ q.inside.2) (yes c3 h3)⟩
  have h3 := inside_of h1 h2 (no c3 h3)
  refine ⟨fun h4 => ?_, fun h4 => zero_leaf fun q => ?_⟩
  case refine_2 =>
    have r := z.page ▸ q.reaches
    rw [← z.ends] at r
    exact Nat.not_lt.mpr (Nat.le_trans (Nat.le_add_right _ _) (Nat.le_of_add_le_add_right r))
      (yes (cmp_lt htop hb) h4)
  have h4 := Nat.le_of_not_lt (no (cmp_lt htop hb) h4)
  have c5 := cmp_lt (is_sub htop hb h4) hoff
  refine ⟨fun h5 => ?_, fun h5 => zero_leaf fun q => ?_⟩
  case refine_2 =>
    have r := z.page ▸ q.reaches
    rw [← z.ends] at r
    refine Nat.not_lt.mpr (Nat.le_sub_of_add_le ?_) (yes c5 h5)
    rw [Nat.add_comm]
    exact Nat.le_of_add_le_add_right r
  have h5 : base + (guest - start) + size ≤ Spec.reach := by
    have := Nat.add_le_add_left (Nat.le_of_not_lt (no c5 h5)) base
    rw [Nat.add_sub_of_le h4] at this
    rw [← z.ends]
    exact Nat.add_le_add_right this size
  have lt := below pos h5
  have hhost := is_add hb hoff (Nat.lt_trans lt (by decide))
  have c6 := cmp_ne (is_mask k hg hmask) h0
  refine ⟨fun h6 => ?_, fun h6 => zero_leaf fun q => differs c6 h6 ?_⟩
  case refine_2 => rw [← z.power, ← z.page]; exact q.whole.1
  have c7 := cmp_ne (is_mask k hhost hmask) h0
  refine ⟨fun h7 => ?_, fun h7 => zero_leaf fun q => differs c7 h7 ?_⟩
  case refine_2 => rw [← z.power, ← z.page]; exact q.whole.2
  have h6 := same c6 h6
  have h7 := same c7 h7
  rw [← z.power] at h6 h7
  have room := word_lt lt z.fits
  refine ret_leaf ⟨z.known, by rw [z.page]; exact ⟨h6, h7⟩, by rw [z.page]; exact ⟨h1, h3⟩, ?_,
    by rw [z.page]; exact h5⟩ ?_
  · rw [Nat.add_assoc, Nat.sub_add_cancel h1]
  · rw [z.marks]
    exact is_add hhost (is_lit bits (Nat.lt_of_le_of_lt (Nat.le_add_left _ _) room)) room

private theorem small_pages : Size 1 0x1000 0xFFF 0x7000000000000067 0xFFFFFFFFFF000 12 :=
  ⟨rfl, rfl, .inl rfl, rfl, rfl, rfl, by decide, by decide⟩

private theorem large_pages : Size 2 0x200000 0x1FFFFF 0x70000000000000E7 0xFFFFFFFE00000 21 :=
  ⟨rfl, rfl, .inr rfl, rfl, rfl, rfl, by decide, by decide⟩

private abbrev v (i : Nat) : SymVal := .scalar (.var i .i64 false)

private abbrev x (i : Nat) : SymScalar := .var i .i64 false

private def treeLeaf : SymPathTree :=
  .splitBool (.cmp .eq (x 0) (lit 1))
    (.splitBool (.cmp .eq (x 0) (lit 2))
      (.ret (.conc (word 0)) [])
      (levelTree (x 1) (x 2) (x 3) (x 4) 0x200000 0x1FFFFF 0x70000000000000E7 0xFFFFFFFE00000))
    (levelTree (x 1) (x 2) (x 3) (x 4) 0x1000 0xFFF 0x7000000000000067 0xFFFFFFFFFF000)

set_option maxRecDepth 4000 in
set_option maxHeartbeats 2000000 in
private theorem treeLeaf_ok : symProgExecTree (entryProgForBody Captured.program 0) [] 200
    (symProgEntry 0 Captured.body_0 [v 0, v 1, v 2, v 3, v 4]) = some treeLeaf := by
  rfl

private theorem v_eval {env : SymEnv} {id : Nat} {b : BitVec 128}
    (hEnv : env id = .scalar ⟨.i64, false, b⟩) (hTr : truncateBits .i64 b = b) :
    (v id).eval env = .scalar ⟨.i64, false, b⟩ := by
  have h := (is_var hEnv hTr).1
  rw [ofNat_toNat] at h
  exact congrArg Val.scalar h

/-- The form in which `Spec` wants an answer. -/
private def Answers (defId : DefId) (args : List Val) (right : Nat → Prop) : Prop :=
  let q : Query := { args := args }
  let ep := entryProgForBody Captured.program defId
  WellFormed ep q ∧ (¬ Diverges ep q) ∧
  ∃ word : BitVec 128, right word.toNat ∧
    Behavior ep q (.returned ⟨.scalar ⟨.i64, false, word⟩, ⟨[]⟩⟩) ∧
    SatisfiesPost ep q (fun out => out = .returned ⟨.scalar ⟨.i64, false, word⟩, ⟨[]⟩⟩)

private theorem leafWord_lt (level guest start len base : Nat) :
    leafWord level guest start len base < intWidthModulus .i64 := by
  unfold leafWord
  cases Decidable.em (Spec.Page level guest start len base (base + (guest - start))) with
  | inr h => rw [ite_eq_right h]; decide
  | inl h =>
    rw [ite_eq_left h]
    cases h.known with
    | inl k => subst k; exact word_lt (below (by decide) h.reaches) (by decide)
    | inr k => subst k; exact word_lt (below (by decide) h.reaches) (by decide)

private theorem leaf_core (b0 b1 b2 b3 b4 : BitVec 128)
    (t0 : truncateBits .i64 b0 = b0) (t1 : truncateBits .i64 b1 = b1)
    (t2 : truncateBits .i64 b2 = b2) (t3 : truncateBits .i64 b3 = b3)
    (t4 : truncateBits .i64 b4 = b4)
    (hV : ValidEntryArgs Captured.body_0 [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩,
      .scalar ⟨.i64, false, b2⟩, .scalar ⟨.i64, false, b3⟩, .scalar ⟨.i64, false, b4⟩]) :
    Answers 0 [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩, .scalar ⟨.i64, false, b2⟩,
        .scalar ⟨.i64, false, b3⟩, .scalar ⟨.i64, false, b4⟩]
      (Spec.SatisfiesLeaf b0.toNat b1.toNat b2.toNat b3.toNat b4.toNat) := by
  let env : SymEnv := fun i =>
    match i with
    | 0 => .scalar ⟨.i64, false, b0⟩
    | 1 => .scalar ⟨.i64, false, b1⟩
    | 2 => .scalar ⟨.i64, false, b2⟩
    | 3 => .scalar ⟨.i64, false, b3⟩
    | _ => .scalar ⟨.i64, false, b4⟩
  have e0 : Is env _ _ := is_var (id := 0) rfl t0
  have e1 : Is env _ _ := is_var (id := 1) rfl t1
  have e2 : Is env _ _ := is_var (id := 2) rfl t2
  have e3 : Is env _ _ := is_var (id := 3) rfl t3
  have e4 : Is env _ _ := is_var (id := 4) rfl t4
  have hMap : [v 0, v 1, v 2, v 3, v 4].map (SymVal.eval env) =
      [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩, .scalar ⟨.i64, false, b2⟩,
        .scalar ⟨.i64, false, b3⟩, .scalar ⟨.i64, false, b4⟩] := by
    dsimp only [List.map]
    rw [v_eval (env := env) (id := 0) rfl t0, v_eval (env := env) (id := 1) rfl t1,
      v_eval (env := env) (id := 2) rfl t2, v_eval (env := env) (id := 3) rfl t3,
      v_eval (env := env) (id := 4) rfl t4]
  have hHolds : SymTreeHolds (entryProgForBody Captured.program 0) env
      (fun x => x = word (leafWord b0.toNat b1.toNat b2.toNat b3.toNat b4.toNat)) treeLeaf := by
    have c1 := cmp_eq e0 (is_lit (env := env) 1 (by decide))
    have c2 := cmp_eq e0 (is_lit (env := env) 2 (by decide))
    refine ⟨fun h1 => ⟨fun h2 => zero_leaf fun q => ?_, fun h2 => ?_⟩, fun h1 => ?_⟩
    · exact q.known.elim (no c1 h1) (no c2 h2)
    · have h2 := yes c2 h2
      rw [h2]
      exact leaf_level (p := entryProgForBody Captured.program 0) large_pages e1 e2 e3 e4
    · have h1 := yes c1 h1
      rw [h1]
      exact leaf_level (p := entryProgForBody Captured.program 0) small_pages e1 e2 e3 e4
  have hRes := symProgExecTree_entry_eq_behavior (p := Captured.program) (defId := 0)
    (cuts := []) (fuel := 200) rfl rfl env (by rw [hMap]; exact hV) (t := treeLeaf) treeLeaf_ok hHolds
  dsimp only at hRes
  rw [hMap] at hRes
  refine ⟨hRes.1, hRes.2.2.1, _, ?_, hRes.2.1, hRes.2.2.2 _ rfl⟩
  rw [toNat_ofNat (leafWord_lt ..)]
  exact leafWord_ok ..

/-! ## `link` (`body_1`) -/

private noncomputable def treeLink : SymPathTree :=
  match symProgExecTree (entryProgForBody Captured.program 1) [] 160
      (symProgEntry 1 Captured.body_1 [v 0, v 1, v 2, v 3]) with
  | some t => t
  | none => .ret (.conc .unit) []

private theorem linkWord_lt (level table area areaLen : Nat) :
    linkWord level table area areaLen < intWidthModulus .i64 := by
  unfold linkWord
  cases Decidable.em (Spec.Table level table area areaLen) with
  | inr h => rw [ite_eq_right h]; decide
  | inl h =>
    rw [ite_eq_left h]
    have lt := below (by decide) h.reaches
    match h.known with
    | .inl k => subst k; exact word_lt lt (by decide)
    | .inr (.inl k) => subst k; exact word_lt lt (by decide)
    | .inr (.inr k) => subst k; exact word_lt lt (by decide)

private theorem link_core (b0 b1 b2 b3 : BitVec 128)
    (t0 : truncateBits .i64 b0 = b0) (t1 : truncateBits .i64 b1 = b1)
    (t2 : truncateBits .i64 b2 = b2) (t3 : truncateBits .i64 b3 = b3)
    (hV : ValidEntryArgs Captured.body_1 [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩,
      .scalar ⟨.i64, false, b2⟩, .scalar ⟨.i64, false, b3⟩]) :
    Answers 1 [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩, .scalar ⟨.i64, false, b2⟩,
        .scalar ⟨.i64, false, b3⟩]
      (Spec.SatisfiesLink b0.toNat b1.toNat b2.toNat b3.toNat) := by
  let env : SymEnv := fun i =>
    match i with
    | 0 => .scalar ⟨.i64, false, b0⟩
    | 1 => .scalar ⟨.i64, false, b1⟩
    | 2 => .scalar ⟨.i64, false, b2⟩
    | _ => .scalar ⟨.i64, false, b3⟩
  have e0 : Is env _ _ := is_var (id := 0) rfl t0
  have e1 : Is env _ _ := is_var (id := 1) rfl t1
  have e2 : Is env _ _ := is_var (id := 2) rfl t2
  have e3 : Is env _ _ := is_var (id := 3) rfl t3
  have hMap : [v 0, v 1, v 2, v 3].map (SymVal.eval env) =
      [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩, .scalar ⟨.i64, false, b2⟩,
        .scalar ⟨.i64, false, b3⟩] := by
    dsimp only [List.map]
    rw [v_eval (env := env) (id := 0) rfl t0, v_eval (env := env) (id := 1) rfl t1,
      v_eval (env := env) (id := 2) rfl t2, v_eval (env := env) (id := 3) rfl t3]
  have hHolds : SymTreeHolds (entryProgForBody Captured.program 1) env
      (fun x => x = word (linkWord b0.toNat b1.toNat b2.toNat b3.toNat)) treeLink := by
    have hsize := is_lit (env := env) 0x1000 (by decide)
    have c1 := cmp_lt e1 e2
    refine ⟨fun h1 => ?_, fun h1 => zero_link fun q => Nat.not_lt.mpr q.inside.1 (yes c1 h1)⟩
    have h1 := Nat.le_of_not_lt (no c1 h1)
    have c2 := cmp_lt e3 hsize
    refine ⟨fun h2 => ?_, fun h2 => zero_link fun q =>
      Nat.not_lt.mpr (size_le h1 q.inside.2) (yes c2 h2)⟩
    have h2 := Nat.le_of_not_lt (no c2 h2)
    have c3 := cmp_lt (is_sub e3 hsize h2) (is_sub e1 e2 h1)
    refine ⟨fun h3 => ?_, fun h3 => zero_link fun q => offset_le h1 q.inside.2 (yes c3 h3)⟩
    have h3 := inside_of h1 h2 (no c3 h3)
    have c4 := cmp_ne (is_mask 12 e1 (is_lit (env := env) 0xFFF (by decide)))
      (is_lit (env := env) 0 (by decide))
    refine ⟨fun h4 => ?_, fun h4 => zero_link fun q => differs c4 h4 q.whole⟩
    have h4 := same c4 h4
    have c5 := cmp_lt (is_lit (env := env) 0xFFFFFFFFFF000 (by decide)) e1
    refine ⟨fun h5 => ?_, fun h5 => zero_link fun q =>
      Nat.not_lt.mpr (Nat.le_of_add_le_add_right (b := 4096) q.reaches) (yes c5 h5)⟩
    have h5 : b1.toNat + 4096 ≤ Spec.reach :=
      Nat.add_le_add_right (Nat.le_of_not_lt (no c5 h5)) 4096
    have lt := below (by decide) h5
    have c6 := cmp_eq e0 (is_lit (env := env) 2 (by decide))
    have c7 := cmp_eq e0 (is_lit (env := env) 3 (by decide))
    have c8 := cmp_eq e0 (is_lit (env := env) 4 (by decide))
    refine ⟨fun h6 => ⟨fun h7 => ⟨fun h8 => zero_link fun q => ?_, fun h8 => ?_⟩, fun h7 => ?_⟩,
      fun h6 => ?_⟩
    · exact q.known.elim (no c6 h6) (fun g => g.elim (no c7 h7) (no c8 h8))
    · have h8 := yes c8 h8
      rw [h8]
      exact ret_link ⟨.inr (.inr rfl), h4, ⟨h1, h3⟩, h5⟩
        (is_add e1 (is_lit _ (by decide)) (word_lt lt (by decide)))
    · have h7 := yes c7 h7
      rw [h7]
      exact ret_link ⟨.inr (.inl rfl), h4, ⟨h1, h3⟩, h5⟩
        (is_add e1 (is_lit _ (by decide)) (word_lt lt (by decide)))
    · have h6 := yes c6 h6
      rw [h6]
      exact ret_link ⟨.inl rfl, h4, ⟨h1, h3⟩, h5⟩
        (is_add e1 (is_lit _ (by decide)) (word_lt lt (by decide)))
  have hRes := symProgExecTree_entry_eq_behavior (p := Captured.program) (defId := 1)
    (cuts := []) (fuel := 160) rfl rfl env (by rw [hMap]; exact hV) (t := treeLink) rfl hHolds
  dsimp only at hRes
  rw [hMap] at hRes
  refine ⟨hRes.1, hRes.2.2.1, _, ?_, hRes.2.1, hRes.2.2.2 _ rfl⟩
  rw [toNat_ofNat (linkWord_lt ..)]
  exact linkWord_ok ..

/-! ## All arguments a caller can pass -/

private theorem leaf_args {args : List Val} (hV : ValidEntryArgs Captured.body_0 args) :
    ∃ b0 b1 b2 b3 b4 : BitVec 128, args = [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩,
        .scalar ⟨.i64, false, b2⟩, .scalar ⟨.i64, false, b3⟩, .scalar ⟨.i64, false, b4⟩] ∧
      Answers 0 args (Spec.SatisfiesLeaf b0.toNat b1.toNat b2.toNat b3.toNat b4.toNat) := by
  let ⟨_, _, r0, c0, m0⟩ := checkArgsMatch_cons_iff.mp hV
  let ⟨_, _, r1, c1, m1⟩ := checkArgsMatch_cons_iff.mp m0
  let ⟨_, _, r2, c2, m2⟩ := checkArgsMatch_cons_iff.mp m1
  let ⟨_, _, r3, c3, m3⟩ := checkArgsMatch_cons_iff.mp m2
  let ⟨_, _, r4, c4, m4⟩ := checkArgsMatch_cons_iff.mp m3
  have r5 := checkArgsMatch_nil_iff.mp m4
  let ⟨b0, v0, t0⟩ := checkVal_int_iff.mp c0
  let ⟨b1, v1, t1⟩ := checkVal_int_iff.mp c1
  let ⟨b2, v2, t2⟩ := checkVal_int_iff.mp c2
  let ⟨b3, v3, t3⟩ := checkVal_int_iff.mp c3
  let ⟨b4, v4, t4⟩ := checkVal_int_iff.mp c4
  subst r5 v0 v1 v2 v3 v4 r4 r3 r2 r1 r0
  exact ⟨b0, b1, b2, b3, b4, rfl, leaf_core b0 b1 b2 b3 b4 t0 t1 t2 t3 t4 hV⟩

private theorem link_args {args : List Val} (hV : ValidEntryArgs Captured.body_1 args) :
    ∃ b0 b1 b2 b3 : BitVec 128, args = [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩,
        .scalar ⟨.i64, false, b2⟩, .scalar ⟨.i64, false, b3⟩] ∧
      Answers 1 args (Spec.SatisfiesLink b0.toNat b1.toNat b2.toNat b3.toNat) := by
  let ⟨_, _, r0, c0, m0⟩ := checkArgsMatch_cons_iff.mp hV
  let ⟨_, _, r1, c1, m1⟩ := checkArgsMatch_cons_iff.mp m0
  let ⟨_, _, r2, c2, m2⟩ := checkArgsMatch_cons_iff.mp m1
  let ⟨_, _, r3, c3, m3⟩ := checkArgsMatch_cons_iff.mp m2
  have r4 := checkArgsMatch_nil_iff.mp m3
  let ⟨b0, v0, t0⟩ := checkVal_int_iff.mp c0
  let ⟨b1, v1, t1⟩ := checkVal_int_iff.mp c1
  let ⟨b2, v2, t2⟩ := checkVal_int_iff.mp c2
  let ⟨b3, v3, t3⟩ := checkVal_int_iff.mp c3
  subst r4 v0 v1 v2 v3 r3 r2 r1 r0
  exact ⟨b0, b1, b2, b3, rfl, link_core b0 b1 b2 b3 t0 t1 t2 t3 hV⟩

public theorem verify : Expected.claim := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, by decide, ?_,
    ⟨0, Captured.body_0, rfl, by decide, fun args hV => ?_⟩,
    ⟨1, Captured.body_1, rfl, by decide, fun args hV => ?_⟩⟩
  · intro defId body hFound
    match defId with
    | 0 =>
      have e : Captured.body_0 = body := Option.some.inj hFound
      subst e
      exact ⟨hFound, by decide, fun args hV _ => let ⟨_, _, _, _, _, _, h⟩ := leaf_args hV; h.1⟩
    | 1 =>
      have e : Captured.body_1 = body := Option.some.inj hFound
      subst e
      exact ⟨hFound, by decide, fun args hV _ => let ⟨_, _, _, _, _, h⟩ := link_args hV; h.1⟩
    | _ + 2 => cases hFound
  · let ⟨_, _, _, _, _, e, h⟩ := leaf_args hV
    subst e
    exact h
  · let ⟨_, _, _, _, e, h⟩ := link_args hV
    subst e
    exact h

end Proof
