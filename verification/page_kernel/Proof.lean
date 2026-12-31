/-
  Proof that the compiled body of `crates/region/src/page_kernel.rs` meets
  `Spec.lean`. Anneal turns the body into a tree of comparisons. For every way
  through that tree, the proof shows that its answer is the one the spec wants.
  The first section is the same as in `table_kernel`.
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

private theorem cmp_le {env : SymEnv} {l r : SymScalar} {a b : Nat} (hl : Is env l a)
    (hr : Is env r b) : (SymBool.cmp .le l r).eval env = decide (a ≤ b) := by
  dsimp only [SymBool.eval]
  rw [hl.1, hr.1, evalBinOpComp_eq, (evalBinOp_cmp_eq .i64 false _ _).2.2.2.1,
    decode hl.2, decode hr.2]
  dsimp only
  cases h : decide (a ≤ b) with
  | true => exact decide_eq_true (Int.ofNat_le.mpr (of_decide_eq_true h))
  | false => exact decide_eq_false (fun g => of_decide_eq_false h (Int.ofNat_le.mp g))

/-! ## The arithmetic, free of any compiled code -/

/-- `len` bytes from `base` on end at or below `limit`, said without a sum. -/
private theorem fits_of {base len limit : Nat} (h : len ≤ limit) :
    base ≤ limit - len ↔ base + len ≤ limit :=
  ⟨fun hb => by have := Nat.add_le_add_right hb len; rwa [Nat.sub_add_cancel h] at this,
   fun hb => by have := Nat.sub_le_sub_right hb len; rwa [Nat.add_sub_cancel] at this⟩

private theorem len_le {base len limit : Nat} (h : base + len ≤ limit) : len ≤ limit :=
  Nat.le_trans (Nat.le_add_left _ _) h

private instance (base len start low high : Nat) : Decidable (Spec.Usable base len start low high) :=
  decidable_of_iff
    (0 < len ∧ (base % 4096 = 0 ∧ len % 4096 = 0 ∧ start % 4096 = 0) ∧
      (low ≤ base ∧ base + len ≤ high) ∧ base + len ≤ 4503599627370496 ∧
      start + len ≤ 281474976710656)
    ⟨fun h => ⟨h.1, h.2.1, h.2.2.1, h.2.2.2.1, h.2.2.2.2⟩,
     fun h => ⟨h.some, h.whole, h.inside, h.reaches, h.seen⟩⟩

/-! ## `range_usable` (`body_0`) -/

/-- The form in which `Spec` wants an answer. -/
private def Answers (defId : DefId) (args : List Val) (right : Bool → Prop) : Prop :=
  let q : Query := { args := args }
  let ep := entryProgForBody Captured.program defId
  WellFormed ep q ∧ (¬ Diverges ep q) ∧
  ∃ ok : Bool, right ok ∧
    Behavior ep q (.returned ⟨.bool ok, ⟨[]⟩⟩) ∧
    SatisfiesPost ep q (fun out => out = .returned ⟨.bool ok, ⟨[]⟩⟩)

private abbrev v (i : Nat) : SymVal := .scalar (.var i .i64 false)

private abbrev x (i : Nat) : SymScalar := .var i .i64 false

private abbrev lit (n : Nat) : SymScalar := .lit ⟨.i64, false, BitVec.ofNat 128 n⟩

private def refuse : SymPathTree := .ret (.conc (.bool false)) []

private def tree : SymPathTree :=
  .splitBool (.cmp .eq (x 1) (lit 0))
    (.splitBool (.cmp .ne (.binOp .bitAnd (x 0) (lit 0xFFF)) (lit 0))
      (.splitBool (.cmp .ne (.binOp .bitAnd (x 1) (lit 0xFFF)) (lit 0))
        (.splitBool (.cmp .ne (.binOp .bitAnd (x 2) (lit 0xFFF)) (lit 0))
          (.splitBool (.cmp .lt (x 0) (x 3))
            (.splitBool (.cmp .lt (x 4) (x 1))
              (.splitBool (.cmp .lt (lit 0x1000000000000) (x 1))
                (.splitBool (.cmp .lt (.binOp .sub (x 4) (x 1)) (x 0))
                  (.splitBool (.cmp .lt (.binOp .sub (lit 0x10000000000000) (x 1)) (x 0))
                    (.ret (.bool (.cmp .le (x 2) (.binOp .sub (lit 0x1000000000000) (x 1)))) [])
                    refuse)
                  refuse)
                refuse)
              refuse)
            refuse)
          refuse)
        refuse)
      refuse)
    refuse

set_option maxRecDepth 4000 in
set_option maxHeartbeats 2000000 in
private theorem tree_ok : symProgExecTree (entryProgForBody Captured.program 0) [] 200
    (symProgEntry 0 Captured.body_0 [v 0, v 1, v 2, v 3, v 4]) = some tree := by
  rfl

private theorem refused {env : SymEnv} {p : Prop} [Decidable p] (h : ¬ p) :
    condsHold env [] = true ∧ (SymVal.conc (.bool false)).eval env = .bool (decide p) :=
  ⟨rfl, by rw [decide_eq_false h]; rfl⟩

private theorem v_eval {env : SymEnv} {id : Nat} {b : BitVec 128}
    (hEnv : env id = .scalar ⟨.i64, false, b⟩) (hTr : truncateBits .i64 b = b) :
    (v id).eval env = .scalar ⟨.i64, false, b⟩ := by
  have h := (is_var hEnv hTr).1
  rw [ofNat_toNat] at h
  exact congrArg Val.scalar h

private theorem core (b0 b1 b2 b3 b4 : BitVec 128)
    (t0 : truncateBits .i64 b0 = b0) (t1 : truncateBits .i64 b1 = b1)
    (t2 : truncateBits .i64 b2 = b2) (t3 : truncateBits .i64 b3 = b3)
    (t4 : truncateBits .i64 b4 = b4)
    (hV : ValidEntryArgs Captured.body_0 [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩,
      .scalar ⟨.i64, false, b2⟩, .scalar ⟨.i64, false, b3⟩, .scalar ⟨.i64, false, b4⟩]) :
    Answers 0 [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩, .scalar ⟨.i64, false, b2⟩,
        .scalar ⟨.i64, false, b3⟩, .scalar ⟨.i64, false, b4⟩]
      (Spec.SatisfiesUsable b0.toNat b1.toNat b2.toNat b3.toNat b4.toNat) := by
  let env : SymEnv := fun i =>
    match i with
    | 0 => .scalar ⟨.i64, false, b0⟩
    | 1 => .scalar ⟨.i64, false, b1⟩
    | 2 => .scalar ⟨.i64, false, b2⟩
    | 3 => .scalar ⟨.i64, false, b3⟩
    | _ => .scalar ⟨.i64, false, b4⟩
  have base : Is env _ _ := is_var (id := 0) rfl t0
  have len : Is env _ _ := is_var (id := 1) rfl t1
  have start : Is env _ _ := is_var (id := 2) rfl t2
  have low : Is env _ _ := is_var (id := 3) rfl t3
  have high : Is env _ _ := is_var (id := 4) rfl t4
  have hMap : [v 0, v 1, v 2, v 3, v 4].map (SymVal.eval env) =
      [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩, .scalar ⟨.i64, false, b2⟩,
        .scalar ⟨.i64, false, b3⟩, .scalar ⟨.i64, false, b4⟩] := by
    dsimp only [List.map]
    rw [v_eval (env := env) (id := 0) rfl t0, v_eval (env := env) (id := 1) rfl t1,
      v_eval (env := env) (id := 2) rfl t2, v_eval (env := env) (id := 3) rfl t3,
      v_eval (env := env) (id := 4) rfl t4]
  have zero : Is env (lit 0) 0 := is_lit 0 (by decide)
  have mask : Is env (lit 0xFFF) (Nat.pow 2 12 - 1) := is_lit _ (by decide)
  have seen : Is env (lit 0x1000000000000) 281474976710656 := is_lit _ (by decide)
  have reach : Is env (lit 0x10000000000000) 4503599627370496 := is_lit _ (by decide)
  have hHolds : SymTreeHolds (entryProgForBody Captured.program 0) env
      (fun r => r = .bool (decide (Spec.Usable b0.toNat b1.toNat b2.toNat b3.toNat b4.toNat))) tree := by
    dsimp only [tree, refuse, SymTreeHolds]
    have c1 := cmp_eq len zero
    refine ⟨fun h1 => ?_, fun h1 => refused fun u => Nat.ne_of_gt u.some (yes c1 h1)⟩
    have h1 := Nat.pos_of_ne_zero (no c1 h1)
    have c2 := cmp_ne (is_mask 12 base mask) zero
    refine ⟨fun h2 => ?_, fun h2 => refused fun u => differs c2 h2 u.whole.1⟩
    have c3 := cmp_ne (is_mask 12 len mask) zero
    refine ⟨fun h3 => ?_, fun h3 => refused fun u => differs c3 h3 u.whole.2.1⟩
    have c4 := cmp_ne (is_mask 12 start mask) zero
    refine ⟨fun h4 => ?_, fun h4 => refused fun u => differs c4 h4 u.whole.2.2⟩
    have c5 := cmp_lt base low
    refine ⟨fun h5 => ?_, fun h5 => refused fun u => Nat.not_lt.mpr u.inside.1 (yes c5 h5)⟩
    have h5 := Nat.le_of_not_lt (no c5 h5)
    have c6 := cmp_lt high len
    refine ⟨fun h6 => ?_, fun h6 => refused fun u =>
      Nat.not_lt.mpr (len_le u.inside.2) (yes c6 h6)⟩
    have h6 := Nat.le_of_not_lt (no c6 h6)
    have c7 := cmp_lt seen len
    refine ⟨fun h7 => ?_, fun h7 => refused fun u => Nat.not_lt.mpr (len_le u.seen) (yes c7 h7)⟩
    have h7 := Nat.le_of_not_lt (no c7 h7)
    have h7' := Nat.le_trans h7 (by decide : 281474976710656 ≤ 4503599627370496)
    have c8 := cmp_lt (is_sub high len h6) base
    refine ⟨fun h8 => ?_, fun h8 => refused fun u =>
      Nat.not_lt.mpr ((fits_of h6).mpr u.inside.2) (yes c8 h8)⟩
    have h8 := (fits_of h6).mp (Nat.le_of_not_lt (no c8 h8))
    have c9 := cmp_lt (is_sub reach len h7') base
    refine ⟨fun h9 => ?_, fun h9 => refused fun u =>
      Nat.not_lt.mpr ((fits_of h7').mpr u.reaches) (yes c9 h9)⟩
    have h9 := (fits_of h7').mp (Nat.le_of_not_lt (no c9 h9))
    refine ⟨rfl, congrArg Val.bool ((cmp_le start (is_sub seen len h7)).trans ?_)⟩
    cases Decidable.em (b2.toNat + b1.toNat ≤ 281474976710656) with
    | inl h => rw [decide_eq_true ((fits_of h7).mpr h), decide_eq_true
        (⟨h1, ⟨same c2 h2, same c3 h3, same c4 h4⟩, ⟨h5, h8⟩, h9, h⟩ : Spec.Usable _ _ _ _ _)]
    | inr h => rw [decide_eq_false fun g => h ((fits_of h7).mp g),
        decide_eq_false fun (u : Spec.Usable _ _ _ _ _) => h u.seen]
  have hRes := symProgExecTree_entry_eq_behavior (p := Captured.program) (defId := 0)
    (cuts := []) (fuel := 200) rfl rfl env (by rw [hMap]; exact hV) (t := tree) tree_ok hHolds
  dsimp only at hRes
  rw [hMap] at hRes
  exact ⟨hRes.1, hRes.2.2.1, _, ⟨fun h => of_decide_eq_true h, fun h => decide_eq_true h⟩,
    hRes.2.1, hRes.2.2.2 _ rfl⟩

private theorem all_args {args : List Val} (hV : ValidEntryArgs Captured.body_0 args) :
    ∃ b0 b1 b2 b3 b4 : BitVec 128, args = [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩,
        .scalar ⟨.i64, false, b2⟩, .scalar ⟨.i64, false, b3⟩, .scalar ⟨.i64, false, b4⟩] ∧
      Answers 0 args (Spec.SatisfiesUsable b0.toNat b1.toNat b2.toNat b3.toNat b4.toNat) := by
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
  exact ⟨b0, b1, b2, b3, b4, rfl, core b0 b1 b2 b3 b4 t0 t1 t2 t3 t4 hV⟩

public theorem verify : Expected.claim := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, by decide, ?_,
    ⟨0, Captured.body_0, rfl, by decide, fun args hV => ?_⟩⟩
  · intro defId body hFound
    match defId with
    | 0 =>
      have e : Captured.body_0 = body := Option.some.inj hFound
      subst e
      exact ⟨hFound, by decide, fun args hV _ => let ⟨_, _, _, _, _, _, h⟩ := all_args hV; h.1⟩
    | _ + 1 => cases hFound
  · let ⟨_, _, _, _, _, e, h⟩ := all_args hV
    subst e
    exact h

end Proof
