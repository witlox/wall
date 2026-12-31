/-
  Proof that the compiled bodies of `crates/region/src/kernel.rs` meet
  `Spec.lean`. The evaluation lemmas in the first section come from kiseki's
  `inplace_block_extent_kernel` unit (Apache-2.0, same author).
-/
module
prelude
import Init.Data.Nat.Lemmas
import Init.Data.Int.Order
import Spec
public import Expected
import Anneal.MirWp
import Anneal.MirSymExec.SymTree

namespace Proof

open Trusted.MirAst Trusted.MirSemantics
open Anneal.MirWp Anneal.MirTotal Anneal.MirSymExec Anneal.MirSymExecCall Anneal.MirSymExec.SymTree

/-! ## Evaluating the captured expressions -/

private theorem toNat_lt_modulus_of_trunc {w : IntWidth} {b : BitVec 128}
    (h : truncateBits w b = b) : b.toNat < intWidthModulus w := by
  rw [← h, toNat_truncateBits]
  exact Nat.mod_lt _ (intWidth_modulus_pos w)

private theorem symScalar_var_eval (env : SymEnv) (id : Nat) (w : IntWidth) (b : BitVec 128)
    (hEnv : env id = .scalar ⟨w, false, b⟩) (hTr : truncateBits w b = b) :
    (SymScalar.var id w false).eval env = ⟨w, false, b⟩ := by
  dsimp only [SymScalar.eval]
  rw [hEnv]
  dsimp only
  rw [truncateBitsComp_eq, hTr]

private theorem symVal_var_eval (env : SymEnv) (id : Nat) (w : IntWidth) (b : BitVec 128)
    (hEnv : env id = .scalar ⟨w, false, b⟩) (hTr : truncateBits w b = b) :
    (SymVal.scalar (.var id w false)).eval env = .scalar ⟨w, false, b⟩ :=
  congrArg Val.scalar (symScalar_var_eval env id w b hEnv hTr)

private theorem symScalar_lit_eval_uint (env : SymEnv) (w : IntWidth) (b : BitVec 128)
    (hLt : b.toNat < intWidthModulus w) :
    (SymScalar.lit ⟨w, false, b⟩).eval env = ⟨w, false, b⟩ := by
  dsimp only [SymScalar.eval]
  rw [truncateBitsComp_eq, truncateBits_of_toNat_lt hLt]

private theorem symBool_cmp_eq_uint {env : SymEnv} {l r : SymScalar}
    {w : IntWidth} {b1 b2 : BitVec 128}
    (hL : l.eval env = ⟨w, false, b1⟩) (hR : r.eval env = ⟨w, false, b2⟩)
    (h1 : b1.toNat < intWidthModulus w) (h2 : b2.toNat < intWidthModulus w) :
    (SymBool.cmp .eq l r).eval env = decide (b1.toNat = b2.toNat) := by
  dsimp only [SymBool.eval]
  rw [hL, hR, evalBinOpComp_eq, (evalBinOp_cmp_eq w false b1 b2).1,
      decodeScalar_unsigned_of_lt h1, decodeScalar_unsigned_of_lt h2]
  dsimp only
  cases hCmp : decide (b1.toNat = b2.toNat) with
  | true =>
    have hEq : Int.ofNat b1.toNat = Int.ofNat b2.toNat := congrArg Int.ofNat (of_decide_eq_true hCmp)
    exact int_beq_iff_eq.mpr hEq
  | false =>
    have hNe : b1.toNat ≠ b2.toNat := of_decide_eq_false hCmp
    cases hBeq : (Int.ofNat b1.toNat == Int.ofNat b2.toNat) with
    | false => rfl
    | true => exact False.elim (hNe (Int.ofNat.inj (int_beq_iff_eq.mp hBeq)))

private theorem symBool_cmp_lt_uint {env : SymEnv} {l r : SymScalar}
    {w : IntWidth} {b1 b2 : BitVec 128}
    (hL : l.eval env = ⟨w, false, b1⟩) (hR : r.eval env = ⟨w, false, b2⟩)
    (h1 : b1.toNat < intWidthModulus w) (h2 : b2.toNat < intWidthModulus w) :
    (SymBool.cmp .lt l r).eval env = decide (b1.toNat < b2.toNat) := by
  dsimp only [SymBool.eval]
  rw [hL, hR, evalBinOpComp_eq, (evalBinOp_cmp_eq w false b1 b2).2.2.1,
      decodeScalar_unsigned_of_lt h1, decodeScalar_unsigned_of_lt h2]
  dsimp only
  cases hCmp : decide (b1.toNat < b2.toNat) with
  | true => exact decide_eq_true (Int.ofNat_lt.mpr (of_decide_eq_true hCmp))
  | false => exact decide_eq_false (fun h => (of_decide_eq_false hCmp) (Int.ofNat_lt.mp h))

private theorem symBool_cmp_le_uint {env : SymEnv} {l r : SymScalar}
    {w : IntWidth} {b1 b2 : BitVec 128}
    (hL : l.eval env = ⟨w, false, b1⟩) (hR : r.eval env = ⟨w, false, b2⟩)
    (h1 : b1.toNat < intWidthModulus w) (h2 : b2.toNat < intWidthModulus w) :
    (SymBool.cmp .le l r).eval env = decide (b1.toNat ≤ b2.toNat) := by
  dsimp only [SymBool.eval]
  rw [hL, hR, evalBinOpComp_eq, (evalBinOp_cmp_eq w false b1 b2).2.2.2.1,
      decodeScalar_unsigned_of_lt h1, decodeScalar_unsigned_of_lt h2]
  dsimp only
  cases hCmp : decide (b1.toNat ≤ b2.toNat) with
  | true => exact decide_eq_true (Int.ofNat_le.mpr (of_decide_eq_true hCmp))
  | false => exact decide_eq_false (fun h => (of_decide_eq_false hCmp) (Int.ofNat_le.mp h))

private theorem symScalar_sub_uint {env : SymEnv} {l r : SymScalar}
    {w : IntWidth} {b1 b2 : BitVec 128}
    (hL : l.eval env = ⟨w, false, b1⟩) (hR : r.eval env = ⟨w, false, b2⟩)
    (h1 : b1.toNat < intWidthModulus w) (h2 : b2.toNat < intWidthModulus w)
    (hLe : b2.toNat ≤ b1.toNat) :
    (SymScalar.binOp .sub l r).eval env =
      ⟨w, false, BitVec.ofNat 128 (b1.toNat - b2.toNat)⟩ := by
  dsimp only [SymScalar.eval]
  rw [hL, hR, evalBinOpComp_eq, evalBinOp_sub_unsigned_eq w h1 h2]
  dsimp only
  have hb2M : b2.toNat ≤ intWidthModulus w := Nat.le_of_lt h2
  have e1 : b1.toNat + (intWidthModulus w - b2.toNat) =
      (b1.toNat - b2.toNat) + b2.toNat + (intWidthModulus w - b2.toNat) := by
    rw [Nat.sub_add_cancel hLe]
  have e2 : (b1.toNat - b2.toNat) + b2.toNat + (intWidthModulus w - b2.toNat) =
      (b1.toNat - b2.toNat) + intWidthModulus w := by
    rw [Nat.add_assoc, Nat.add_comm b2.toNat, Nat.sub_add_cancel hb2M]
  have hSubLt : b1.toNat - b2.toNat < intWidthModulus w :=
    Nat.lt_of_le_of_lt (Nat.sub_le _ _) h1
  have hModEq : Nat.mod (b1.toNat + (intWidthModulus w - b2.toNat)) (intWidthModulus w) =
      b1.toNat - b2.toNat := by
    change (b1.toNat + (intWidthModulus w - b2.toNat)) % intWidthModulus w = b1.toNat - b2.toNat
    rw [e1.trans e2, Nat.add_mod_right, Nat.mod_eq_of_lt hSubLt]
  rw [hModEq]

/-- `x <= y - z` as compiled is `x <= y - z` in plain numbers when `z <= y`. -/
private theorem le_sub_eval {env : SymEnv} {x y z : SymScalar} {bx bY bz : BitVec 128}
    (hx : x.eval env = ⟨.i64, false, bx⟩) (hy : y.eval env = ⟨.i64, false, bY⟩)
    (hz : z.eval env = ⟨.i64, false, bz⟩)
    (mx : bx.toNat < intWidthModulus .i64) (my : bY.toNat < intWidthModulus .i64)
    (mz : bz.toNat < intWidthModulus .i64) (hle : bz.toNat ≤ bY.toNat) :
    (SymBool.cmp .le x (.binOp .sub y z)).eval env =
      decide (bx.toNat ≤ bY.toNat - bz.toNat) := by
  have hLt : bY.toNat - bz.toNat < intWidthModulus .i64 :=
    Nat.lt_of_le_of_lt (Nat.sub_le _ _) my
  have hNat : (BitVec.ofNat 128 (bY.toNat - bz.toNat)).toNat = bY.toNat - bz.toNat :=
    Nat.mod_eq_of_lt (Nat.lt_trans hLt (by decide))
  rw [symBool_cmp_le_uint hx (symScalar_sub_uint hy hz my mz hle) mx (by rw [hNat]; exact hLt),
      hNat]

/-! ## The arithmetic, free of any compiled code -/

private theorem fits_of {base len limit : Nat} (h : len ≤ limit) :
    base ≤ limit - len ↔ base + len ≤ limit :=
  ⟨fun hb => by have := Nat.add_le_add_right hb len; rwa [Nat.sub_add_cancel h] at this,
   fun hb => by have := Nat.sub_le_sub_right hb len; rwa [Nat.add_sub_cancel] at this⟩

/-- The range that starts first ends before the other starts: nothing in common. -/
private theorem apart {lo loLen hi : Nat} (hle : lo ≤ hi) (h : loLen ≤ hi - lo) :
    ∀ x, x < lo + loLen → hi ≤ x → False := fun _ h1 h2 =>
  have : loLen + lo ≤ hi := (fits_of hle).mp h
  Nat.lt_irrefl _ (Nat.lt_of_lt_of_le h1 (Nat.le_trans (Nat.add_comm lo loLen ▸ this) h2))

/-- It does not: the start of the second range is in both. -/
private theorem touch {lo loLen hi : Nat} (hle : lo ≤ hi) (h : ¬ loLen ≤ hi - lo) :
    hi < lo + loLen :=
  Nat.lt_of_not_le (fun h2 => h ((fits_of hle).mpr (Nat.add_comm lo loLen ▸ h2)))

private def disjointAnswer (a aLen b bLen : Nat) : Bool :=
  match decide (b < a) with
  | true => decide (bLen ≤ a - b)
  | false => decide (aLen ≤ b - a)

private theorem disjointAnswer_ok (a aLen b bLen : Nat) :
    Spec.SatisfiesDisjoint a aLen b bLen (disjointAnswer a aLen b bLen) := by
  unfold disjointAnswer
  cases hlt : decide (b < a) with
  | true =>
    have hle : b ≤ a := Nat.le_of_lt (of_decide_eq_true hlt)
    refine ⟨fun h ⟨x, hx⟩ => apart hle (of_decide_eq_true h) x hx.2.2 hx.1.1, fun h ha _ => ?_⟩
    exact ⟨a, ⟨Nat.le_refl _, Nat.lt_add_of_pos_right ha⟩, hle, touch hle (of_decide_eq_false h)⟩
  | false =>
    have hle : a ≤ b := Nat.le_of_not_lt (of_decide_eq_false hlt)
    refine ⟨fun h ⟨x, hx⟩ => apart hle (of_decide_eq_true h) x hx.1.2 hx.2.1, fun h _ hb => ?_⟩
    exact ⟨b, ⟨hle, touch hle (of_decide_eq_false h)⟩, Nat.le_refl _, Nat.lt_add_of_pos_right hb⟩

/-! ## `region_fits` (`body_0`) -/

private noncomputable def args3 : List SymVal :=
  [.scalar (.var 0 .i64 false), .scalar (.var 1 .i64 false), .scalar (.var 2 .i64 false)]

private noncomputable def treeFits : SymPathTree :=
  match symProgExecTree (entryProgForBody Captured.program 0) [] 96
      (symProgEntry 0 Captured.body_0 args3) with
  | some t => t
  | none => .ret (.conc .unit) []

private theorem fits_core : ∀ (args : List Val), ValidEntryArgs Captured.body_0 args →
    WellFormed (entryProgForBody Captured.program 0) { args := args } ∧
    match args with
    | [.scalar sBase, .scalar sLen, .scalar sLimit] =>
      let q : Query := { args := args }
      let ep := entryProgForBody Captured.program 0
      WellFormed ep q ∧ (¬ Diverges ep q) ∧
      ∃ ok : Bool,
        Spec.SatisfiesFits sBase.bits.toNat sLen.bits.toNat sLimit.bits.toNat ok ∧
        Behavior ep q (.returned ⟨.bool ok, ⟨[]⟩⟩) ∧
        SatisfiesPost ep q (fun out => out = .returned ⟨.bool ok, ⟨[]⟩⟩)
    | _ => False := by
  intro args hMatch
  let ⟨v0, r0, hr0, hc0, hm0⟩ := checkArgsMatch_cons_iff.mp hMatch
  let ⟨v1, r1, hr1, hc1, hm1⟩ := checkArgsMatch_cons_iff.mp hm0
  let ⟨v2, r2, hr2, hc2, hm2⟩ := checkArgsMatch_cons_iff.mp hm1
  have hr3 : r2 = [] := checkArgsMatch_nil_iff.mp hm2
  let ⟨b0, hv0, hTr0⟩ := checkVal_int_iff.mp hc0
  let ⟨b1, hv1, hTr1⟩ := checkVal_int_iff.mp hc1
  let ⟨b2, hv2, hTr2⟩ := checkVal_int_iff.mp hc2
  have hArgsEq : args = [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩,
      .scalar ⟨.i64, false, b2⟩] := by
    rw [hr0, hr1, hr2, hr3, hv0, hv1, hv2]
  rw [hArgsEq] at hMatch ⊢
  dsimp only
  have hM0 := toNat_lt_modulus_of_trunc hTr0
  have hM1 := toNat_lt_modulus_of_trunc hTr1
  have hM2 := toNat_lt_modulus_of_trunc hTr2
  let env : SymEnv := fun i =>
    match i with
    | 0 => .scalar ⟨.i64, false, b0⟩
    | 1 => .scalar ⟨.i64, false, b1⟩
    | _ => .scalar ⟨.i64, false, b2⟩
  have hEv0 := symScalar_var_eval env 0 .i64 b0 rfl hTr0
  have hEv1 := symScalar_var_eval env 1 .i64 b1 rfl hTr1
  have hEv2 := symScalar_var_eval env 2 .i64 b2 rfl hTr2
  have hMap : args3.map (SymVal.eval env) = [.scalar ⟨.i64, false, b0⟩,
      .scalar ⟨.i64, false, b1⟩, .scalar ⟨.i64, false, b2⟩] := by
    dsimp only [args3, List.map]
    rw [symVal_var_eval env 0 .i64 b0 rfl hTr0, symVal_var_eval env 1 .i64 b1 rfl hTr1,
        symVal_var_eval env 2 .i64 b2 rfl hTr2]
  have hVE : ValidEntryArgs Captured.body_0 (args3.map (SymVal.eval env)) := by
    rw [hMap]; exact hMatch
  let ok : Bool := decide (0 < b1.toNat ∧ b0.toNat + b1.toNat ≤ b2.toNat)
  have hL0 : (BitVec.ofNat 128 0).toNat < intWidthModulus .i64 := by decide
  have hTr : truncateBitsComp .i64 (BitVec.ofNat 128 0) = BitVec.ofNat 128 0 := rfl
  have hZero := symBool_cmp_eq_uint hEv1 (symScalar_lit_eval_uint env .i64 _ hL0) hM1 hL0
  have hBv0 : (BitVec.ofNat 128 0).toNat = 0 := rfl
  have hHolds : SymTreeHolds (entryProgForBody Captured.program 0) env
      (fun v => v = .bool ok) treeFits := by
    dsimp only [treeFits, symProgExecTree, symProgExecTreeStep, SymTreeHolds]
    refine ⟨fun hNz => ?_, fun hZ => ?_⟩
    · rw [hTr, hZero, hBv0] at hNz
      have hPos : 0 < b1.toNat := Nat.pos_of_ne_zero (of_decide_eq_false hNz)
      refine ⟨fun hNotLt => ?_, fun hLt => ?_⟩
      · rw [symBool_cmp_lt_uint hEv2 hEv1 hM2 hM1] at hNotLt
        have hLe : b1.toNat ≤ b2.toNat := Nat.le_of_not_lt (of_decide_eq_false hNotLt)
        refine ⟨rfl, ?_⟩
        dsimp only [SymVal.eval, ok]
        rw [le_sub_eval hEv0 hEv2 hEv1 hM0 hM2 hM1 hLe]
        cases Decidable.em (b0.toNat + b1.toNat ≤ b2.toNat) with
        | inl h => rw [decide_eq_true ((fits_of hLe).mpr h), decide_eq_true ⟨hPos, h⟩]
        | inr h => rw [decide_eq_false (fun g => h ((fits_of hLe).mp g)),
                       decide_eq_false (fun g => h g.2)]
      · rw [symBool_cmp_lt_uint hEv2 hEv1 hM2 hM1] at hLt
        have hGt : b2.toNat < b1.toNat := of_decide_eq_true hLt
        refine ⟨rfl, ?_⟩
        dsimp only [SymVal.eval, SymBool.eval, ok]
        rw [decide_eq_false (fun g => Nat.lt_irrefl _
          (Nat.lt_of_lt_of_le hGt (Nat.le_trans (Nat.le_add_left _ _) g.2)))]
    · rw [hTr, hZero, hBv0] at hZ
      have h0 : b1.toNat = 0 := of_decide_eq_true hZ
      refine ⟨rfl, ?_⟩
      dsimp only [SymVal.eval, SymBool.eval, ok]
      rw [decide_eq_false (fun g => Nat.ne_of_gt g.1 h0)]
  have hRes := symProgExecTree_entry_eq_behavior (p := Captured.program) (defId := 0)
    (cuts := []) (fuel := 96) rfl rfl env hVE (t := treeFits) rfl hHolds
  dsimp only at hRes
  rw [hMap] at hRes
  exact ⟨hRes.1, hRes.1, hRes.2.2.1, ok,
    ⟨fun h => of_decide_eq_true h, fun h => decide_eq_true h⟩, hRes.2.1, hRes.2.2.2 _ rfl⟩

/-! ## `regions_disjoint` (`body_1`) -/

private noncomputable def args4 : List SymVal :=
  [.scalar (.var 0 .i64 false), .scalar (.var 1 .i64 false),
   .scalar (.var 2 .i64 false), .scalar (.var 3 .i64 false)]

private noncomputable def treeDisjoint : SymPathTree :=
  match symProgExecTree (entryProgForBody Captured.program 1) [] 64
      (symProgEntry 1 Captured.body_1 args4) with
  | some t => t
  | none => .ret (.conc .unit) []

private theorem disjoint_core : ∀ (args : List Val), ValidEntryArgs Captured.body_1 args →
    WellFormed (entryProgForBody Captured.program 1) { args := args } ∧
    match args with
    | [.scalar sA, .scalar sALen, .scalar sB, .scalar sBLen] =>
      let q : Query := { args := args }
      let ep := entryProgForBody Captured.program 1
      WellFormed ep q ∧ (¬ Diverges ep q) ∧
      ∃ ok : Bool,
        Spec.SatisfiesDisjoint sA.bits.toNat sALen.bits.toNat sB.bits.toNat sBLen.bits.toNat ok ∧
        Behavior ep q (.returned ⟨.bool ok, ⟨[]⟩⟩) ∧
        SatisfiesPost ep q (fun out => out = .returned ⟨.bool ok, ⟨[]⟩⟩)
    | _ => False := by
  intro args hMatch
  let ⟨v0, r0, hr0, hc0, hm0⟩ := checkArgsMatch_cons_iff.mp hMatch
  let ⟨v1, r1, hr1, hc1, hm1⟩ := checkArgsMatch_cons_iff.mp hm0
  let ⟨v2, r2, hr2, hc2, hm2⟩ := checkArgsMatch_cons_iff.mp hm1
  let ⟨v3, r3, hr3, hc3, hm3⟩ := checkArgsMatch_cons_iff.mp hm2
  have hr4 : r3 = [] := checkArgsMatch_nil_iff.mp hm3
  let ⟨b0, hv0, hTr0⟩ := checkVal_int_iff.mp hc0
  let ⟨b1, hv1, hTr1⟩ := checkVal_int_iff.mp hc1
  let ⟨b2, hv2, hTr2⟩ := checkVal_int_iff.mp hc2
  let ⟨b3, hv3, hTr3⟩ := checkVal_int_iff.mp hc3
  have hArgsEq : args = [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩,
      .scalar ⟨.i64, false, b2⟩, .scalar ⟨.i64, false, b3⟩] := by
    rw [hr0, hr1, hr2, hr3, hr4, hv0, hv1, hv2, hv3]
  rw [hArgsEq] at hMatch ⊢
  dsimp only
  have hM0 := toNat_lt_modulus_of_trunc hTr0
  have hM1 := toNat_lt_modulus_of_trunc hTr1
  have hM2 := toNat_lt_modulus_of_trunc hTr2
  have hM3 := toNat_lt_modulus_of_trunc hTr3
  let env : SymEnv := fun i =>
    match i with
    | 0 => .scalar ⟨.i64, false, b0⟩
    | 1 => .scalar ⟨.i64, false, b1⟩
    | 2 => .scalar ⟨.i64, false, b2⟩
    | _ => .scalar ⟨.i64, false, b3⟩
  have hEv0 := symScalar_var_eval env 0 .i64 b0 rfl hTr0
  have hEv1 := symScalar_var_eval env 1 .i64 b1 rfl hTr1
  have hEv2 := symScalar_var_eval env 2 .i64 b2 rfl hTr2
  have hEv3 := symScalar_var_eval env 3 .i64 b3 rfl hTr3
  have hMap : args4.map (SymVal.eval env) = [.scalar ⟨.i64, false, b0⟩,
      .scalar ⟨.i64, false, b1⟩, .scalar ⟨.i64, false, b2⟩, .scalar ⟨.i64, false, b3⟩] := by
    dsimp only [args4, List.map]
    rw [symVal_var_eval env 0 .i64 b0 rfl hTr0, symVal_var_eval env 1 .i64 b1 rfl hTr1,
        symVal_var_eval env 2 .i64 b2 rfl hTr2, symVal_var_eval env 3 .i64 b3 rfl hTr3]
  have hVE : ValidEntryArgs Captured.body_1 (args4.map (SymVal.eval env)) := by
    rw [hMap]; exact hMatch
  let ok : Bool := disjointAnswer b0.toNat b1.toNat b2.toNat b3.toNat
  have hHolds : SymTreeHolds (entryProgForBody Captured.program 1) env
      (fun v => v = .bool ok) treeDisjoint := by
    dsimp only [treeDisjoint, symProgExecTree, symProgExecTreeStep, SymTreeHolds]
    refine ⟨fun hNotLt => ?_, fun hLt => ?_⟩
    · rw [symBool_cmp_lt_uint hEv2 hEv0 hM2 hM0] at hNotLt
      refine ⟨rfl, ?_⟩
      dsimp only [SymVal.eval, ok, disjointAnswer]
      rw [le_sub_eval hEv1 hEv2 hEv0 hM1 hM2 hM0
        (Nat.le_of_not_lt (of_decide_eq_false hNotLt)), hNotLt]
    · rw [symBool_cmp_lt_uint hEv2 hEv0 hM2 hM0] at hLt
      refine ⟨rfl, ?_⟩
      dsimp only [SymVal.eval, ok, disjointAnswer]
      rw [le_sub_eval hEv3 hEv0 hEv2 hM3 hM0 hM2
        (Nat.le_of_lt (of_decide_eq_true hLt)), hLt]
  have hRes := symProgExecTree_entry_eq_behavior (p := Captured.program) (defId := 1)
    (cuts := []) (fuel := 64) rfl rfl env hVE (t := treeDisjoint) rfl hHolds
  dsimp only at hRes
  rw [hMap] at hRes
  exact ⟨hRes.1, hRes.1, hRes.2.2.1, ok, disjointAnswer_ok _ _ _ _, hRes.2.1, hRes.2.2.2 _ rfl⟩

public theorem verify : Expected.claim := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, by decide, ?_,
    ⟨0, Captured.body_0, rfl, by decide, fun args hV => (fits_core args hV).2⟩,
    ⟨1, Captured.body_1, rfl, by decide, fun args hV => (disjoint_core args hV).2⟩⟩
  intro defId body hFound
  cases defId with
  | zero =>
    have hEq : Captured.body_0 = body := Option.some.inj hFound
    subst hEq; exact ⟨hFound, by decide, fun args hV _ => (fits_core args hV).1⟩
  | succ d1 =>
    cases d1 with
    | zero =>
      have hEq : Captured.body_1 = body := Option.some.inj hFound
      subst hEq; exact ⟨hFound, by decide, fun args hV _ => (disjoint_core args hV).1⟩
    | succ _ => cases hFound

end Proof
