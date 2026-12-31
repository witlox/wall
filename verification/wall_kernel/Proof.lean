/-
  Proof that the compiled bodies of `crates/wall/src/kernel.rs` meet `Spec.lean`.
  Anneal turns each body into a tree of questions. For every way through that tree,
  the proof shows that its answer is the one the spec wants. The first section is
  taken from `table_kernel`.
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

private theorem differs {p : Prop} [Decidable p] {b : Bool} (e : b = !decide p) (h : b = true) :
    ¬ p := by
  cases g : decide p with
  | false => exact of_decide_eq_false g
  | true => rw [e, g] at h; cases h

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

private abbrev b (i : Nat) : SymVal := .bool (.var i)

private abbrev is (i : Nat) : SymBool := .var i

private def refuse : SymPathTree := .ret (.conc (.bool false)) []

private def agree : SymPathTree := .ret (.conc (.bool true)) []

private theorem v_eval {env : SymEnv} {id : Nat} {b : BitVec 128}
    (hEnv : env id = .scalar ⟨.i64, false, b⟩) (hTr : truncateBits .i64 b = b) :
    (v id).eval env = .scalar ⟨.i64, false, b⟩ := by
  have h := (is_var hEnv hTr).1
  rw [ofNat_toNat] at h
  exact congrArg Val.scalar h

/-! ## `plan_counts` (`body_0`) -/

private def counts (number last : Nat) (same again ours both : Bool) : Bool :=
  match ours with
  | true => decide (last < number) || (decide (number = last) && (same && again))
  | false => both

private theorem counts_ok (number last : Nat) (same again ours both : Bool) :
    Spec.SatisfiesCounts number last same again ours both (counts number last same again ours both) := by
  unfold Spec.SatisfiesCounts counts
  cases ours with
  | false =>
    exact ⟨fun h => .inr ⟨rfl, h⟩, fun h => h.elim (fun h => Bool.noConfusion h.1) (fun h => h.2)⟩
  | true =>
    dsimp only
    rw [Bool.or_eq_true, Bool.and_eq_true, Bool.and_eq_true, decide_eq_true_iff, decide_eq_true_iff]
    exact ⟨fun h => .inl ⟨rfl, h⟩, fun h => h.elim (fun h => h.2) (fun h => Bool.noConfusion h.1)⟩

private def treeCounts : SymPathTree :=
  .splitBool (is 4)
    (.ret (.bool (is 5)) [])
    (.splitBool (.cmp .lt (x 1) (x 0))
      (.splitBool (.cmp .ne (x 0) (x 1))
        (.splitBool (is 2) refuse (.ret (.bool (is 3)) []))
        refuse)
      agree)

set_option maxRecDepth 4000 in
private theorem treeCounts_ok : symProgExecTree (entryProgForBody Captured.program 0) [] 200
    (symProgEntry 0 Captured.body_0 [v 0, v 1, b 2, b 3, b 4, b 5]) = some treeCounts := by
  rfl

private theorem counts_core (b0 b1 : BitVec 128) (same again ours both : Bool)
    (t0 : truncateBits .i64 b0 = b0) (t1 : truncateBits .i64 b1 = b1)
    (hV : ValidEntryArgs Captured.body_0 [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩,
      .bool same, .bool again, .bool ours, .bool both]) :
    Answers 0 [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩, .bool same, .bool again,
        .bool ours, .bool both]
      (Spec.SatisfiesCounts b0.toNat b1.toNat same again ours both) := by
  let env : SymEnv := fun i =>
    match i with
    | 0 => .scalar ⟨.i64, false, b0⟩
    | 1 => .scalar ⟨.i64, false, b1⟩
    | 2 => .bool same
    | 3 => .bool again
    | 4 => .bool ours
    | _ => .bool both
  have number : Is env _ _ := is_var (id := 0) rfl t0
  have last : Is env _ _ := is_var (id := 1) rfl t1
  have hMap : [v 0, v 1, b 2, b 3, b 4, b 5].map (SymVal.eval env) =
      [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩, .bool same, .bool again, .bool ours,
        .bool both] := by
    dsimp only [List.map]
    rw [v_eval (env := env) (id := 0) rfl t0, v_eval (env := env) (id := 1) rfl t1]
    rfl
  have hHolds : SymTreeHolds (entryProgForBody Captured.program 0) env
      (fun r => r = .bool (counts b0.toNat b1.toNat same again ours both)) treeCounts := by
    dsimp only [treeCounts, refuse, agree, SymTreeHolds]
    refine ⟨fun h1 => ⟨rfl, ?_⟩, fun h1 => ?_⟩
    · have h1 : ours = false := h1
      subst h1; rfl
    have h1 : ours = true := h1
    subst h1
    have c2 := cmp_lt last number
    refine ⟨fun h2 => ?_, fun h2 => ⟨rfl, ?_⟩⟩
    case refine_2 =>
      unfold counts; dsimp only; rw [c2.symm.trans h2]; rfl
    have h2' := c2.symm.trans h2
    have c3 := cmp_ne number last
    refine ⟨fun h3 => ?_, fun h3 => ⟨rfl, ?_⟩⟩
    case refine_2 =>
      unfold counts; dsimp only; rw [h2', decide_eq_false (differs c3 h3)]; rfl
    have h3' : decide (b0.toNat = b1.toNat) = true := by
      have h := c3.symm.trans h3
      cases e : decide (b0.toNat = b1.toNat) with
      | true => rfl
      | false => rw [e] at h; cases h
    refine ⟨fun h4 => ⟨rfl, ?_⟩, fun h4 => ⟨rfl, ?_⟩⟩
    · have h4 : same = false := h4
      subst h4; unfold counts; dsimp only; rw [h2', h3']; rfl
    · have h4 : same = true := h4
      subst h4; unfold counts; dsimp only; rw [h2', h3']; rfl
  have hRes := symProgExecTree_entry_eq_behavior (p := Captured.program) (defId := 0)
    (cuts := []) (fuel := 200) rfl rfl env (by rw [hMap]; exact hV) (t := treeCounts) treeCounts_ok hHolds
  dsimp only at hRes
  rw [hMap] at hRes
  exact ⟨hRes.1, hRes.2.2.1, _, counts_ok .., hRes.2.1, hRes.2.2.2 _ rfl⟩

/-! ## `brick_ends` (`body_1`) -/

private def ends (runs named same : Bool) : Bool := runs && !(named && same)

private theorem ends_ok (runs named same : Bool) :
    Spec.SatisfiesEnds runs named same (ends runs named same) := by
  unfold Spec.SatisfiesEnds
  cases runs <;> cases named <;> cases same <;> decide

private def treeEnds : SymPathTree :=
  .splitBool (is 0) refuse (.splitBool (is 1) agree (.ret (.bool (.not (is 2))) []))

private theorem treeEnds_ok : symProgExecTree (entryProgForBody Captured.program 1) [] 200
    (symProgEntry 1 Captured.body_1 [b 0, b 1, b 2]) = some treeEnds := by
  rfl

private theorem ends_core (runs named same : Bool)
    (hV : ValidEntryArgs Captured.body_1 [.bool runs, .bool named, .bool same]) :
    Answers 1 [.bool runs, .bool named, .bool same] (Spec.SatisfiesEnds runs named same) := by
  let env : SymEnv := fun i =>
    match i with
    | 0 => .bool runs
    | 1 => .bool named
    | _ => .bool same
  have hHolds : SymTreeHolds (entryProgForBody Captured.program 1) env
      (fun r => r = .bool (ends runs named same)) treeEnds := by
    dsimp only [treeEnds, refuse, agree, SymTreeHolds]
    refine ⟨fun h1 => ⟨rfl, ?_⟩, fun h1 => ⟨fun h2 => ⟨rfl, ?_⟩, fun h2 => ⟨rfl, ?_⟩⟩⟩
    · have h1 : runs = false := h1
      subst h1; rfl
    · have h1 : runs = true := h1
      have h2 : named = false := h2
      subst h1; subst h2; rfl
    · have h1 : runs = true := h1
      have h2 : named = true := h2
      subst h1; subst h2; rfl
  have hRes := symProgExecTree_entry_eq_behavior (p := Captured.program) (defId := 1)
    (cuts := []) (fuel := 200) rfl rfl env (args := [b 0, b 1, b 2]) hV (t := treeEnds) treeEnds_ok hHolds
  exact ⟨hRes.1, hRes.2.2.1, _, ends_ok .., hRes.2.1, hRes.2.2.2 _ rfl⟩

/-! ## `brick_starts` (`body_2`) -/

private def starts (runs named same control : Bool) : Bool := named && (!same || (control && !runs))

private theorem starts_ok (runs named same control : Bool) :
    Spec.SatisfiesStarts runs named same control (starts runs named same control) := by
  unfold Spec.SatisfiesStarts
  cases runs <;> cases named <;> cases same <;> cases control <;> decide

private def treeStarts : SymPathTree :=
  .splitBool (is 1) refuse
    (.splitBool (is 2) agree (.splitBool (is 3) refuse (.ret (.bool (.not (is 0))) [])))

private theorem treeStarts_ok : symProgExecTree (entryProgForBody Captured.program 2) [] 200
    (symProgEntry 2 Captured.body_2 [b 0, b 1, b 2, b 3]) = some treeStarts := by
  rfl

private theorem starts_core (runs named same control : Bool)
    (hV : ValidEntryArgs Captured.body_2 [.bool runs, .bool named, .bool same, .bool control]) :
    Answers 2 [.bool runs, .bool named, .bool same, .bool control]
      (Spec.SatisfiesStarts runs named same control) := by
  let env : SymEnv := fun i =>
    match i with
    | 0 => .bool runs
    | 1 => .bool named
    | 2 => .bool same
    | _ => .bool control
  have hHolds : SymTreeHolds (entryProgForBody Captured.program 2) env
      (fun r => r = .bool (starts runs named same control)) treeStarts := by
    dsimp only [treeStarts, refuse, agree, SymTreeHolds]
    refine ⟨fun h1 => ⟨rfl, ?_⟩, fun h1 => ⟨fun h2 => ⟨rfl, ?_⟩, fun h2 =>
      ⟨fun h3 => ⟨rfl, ?_⟩, fun h3 => ⟨rfl, ?_⟩⟩⟩⟩
    · have h1 : named = false := h1
      subst h1; rfl
    · have h1 : named = true := h1
      have h2 : same = false := h2
      subst h1; subst h2; rfl
    · have h1 : named = true := h1
      have h2 : same = true := h2
      have h3 : control = false := h3
      subst h1; subst h2; subst h3; rfl
    · have h1 : named = true := h1
      have h2 : same = true := h2
      have h3 : control = true := h3
      subst h1; subst h2; subst h3; rfl
  have hRes := symProgExecTree_entry_eq_behavior (p := Captured.program) (defId := 2)
    (cuts := []) (fuel := 200) rfl rfl env (args := [b 0, b 1, b 2, b 3]) hV (t := treeStarts) treeStarts_ok hHolds
  exact ⟨hRes.1, hRes.2.2.1, _, starts_ok .., hRes.2.1, hRes.2.2.2 _ rfl⟩

/-! ## All arguments a caller can pass -/

private theorem counts_args {args : List Val} (hV : ValidEntryArgs Captured.body_0 args) :
    ∃ (b0 b1 : BitVec 128) (same again ours both : Bool),
      args = [.scalar ⟨.i64, false, b0⟩, .scalar ⟨.i64, false, b1⟩, .bool same, .bool again,
        .bool ours, .bool both] ∧
      Answers 0 args (Spec.SatisfiesCounts b0.toNat b1.toNat same again ours both) := by
  let ⟨_, _, r0, c0, m0⟩ := checkArgsMatch_cons_iff.mp hV
  let ⟨_, _, r1, c1, m1⟩ := checkArgsMatch_cons_iff.mp m0
  let ⟨_, _, r2, c2, m2⟩ := checkArgsMatch_cons_iff.mp m1
  let ⟨_, _, r3, c3, m3⟩ := checkArgsMatch_cons_iff.mp m2
  let ⟨_, _, r4, c4, m4⟩ := checkArgsMatch_cons_iff.mp m3
  let ⟨_, _, r5, c5, m5⟩ := checkArgsMatch_cons_iff.mp m4
  have r6 := checkArgsMatch_nil_iff.mp m5
  let ⟨b0, v0, t0⟩ := checkVal_int_iff.mp c0
  let ⟨b1, v1, t1⟩ := checkVal_int_iff.mp c1
  let ⟨b2, v2⟩ := checkVal_bool_iff.mp c2
  let ⟨b3, v3⟩ := checkVal_bool_iff.mp c3
  let ⟨b4, v4⟩ := checkVal_bool_iff.mp c4
  let ⟨b5, v5⟩ := checkVal_bool_iff.mp c5
  subst r6 v0 v1 v2 v3 v4 v5 r5 r4 r3 r2 r1 r0
  exact ⟨b0, b1, b2, b3, b4, b5, rfl, counts_core b0 b1 b2 b3 b4 b5 t0 t1 hV⟩

private theorem ends_args {args : List Val} (hV : ValidEntryArgs Captured.body_1 args) :
    ∃ runs named same : Bool, args = [.bool runs, .bool named, .bool same] ∧
      Answers 1 args (Spec.SatisfiesEnds runs named same) := by
  let ⟨_, _, r0, c0, m0⟩ := checkArgsMatch_cons_iff.mp hV
  let ⟨_, _, r1, c1, m1⟩ := checkArgsMatch_cons_iff.mp m0
  let ⟨_, _, r2, c2, m2⟩ := checkArgsMatch_cons_iff.mp m1
  have r3 := checkArgsMatch_nil_iff.mp m2
  let ⟨b0, v0⟩ := checkVal_bool_iff.mp c0
  let ⟨b1, v1⟩ := checkVal_bool_iff.mp c1
  let ⟨b2, v2⟩ := checkVal_bool_iff.mp c2
  subst r3 v0 v1 v2 r2 r1 r0
  exact ⟨b0, b1, b2, rfl, ends_core b0 b1 b2 hV⟩

private theorem starts_args {args : List Val} (hV : ValidEntryArgs Captured.body_2 args) :
    ∃ runs named same control : Bool,
      args = [.bool runs, .bool named, .bool same, .bool control] ∧
      Answers 2 args (Spec.SatisfiesStarts runs named same control) := by
  let ⟨_, _, r0, c0, m0⟩ := checkArgsMatch_cons_iff.mp hV
  let ⟨_, _, r1, c1, m1⟩ := checkArgsMatch_cons_iff.mp m0
  let ⟨_, _, r2, c2, m2⟩ := checkArgsMatch_cons_iff.mp m1
  let ⟨_, _, r3, c3, m3⟩ := checkArgsMatch_cons_iff.mp m2
  have r4 := checkArgsMatch_nil_iff.mp m3
  let ⟨b0, v0⟩ := checkVal_bool_iff.mp c0
  let ⟨b1, v1⟩ := checkVal_bool_iff.mp c1
  let ⟨b2, v2⟩ := checkVal_bool_iff.mp c2
  let ⟨b3, v3⟩ := checkVal_bool_iff.mp c3
  subst r4 v0 v1 v2 v3 r3 r2 r1 r0
  exact ⟨b0, b1, b2, b3, rfl, starts_core b0 b1 b2 b3 hV⟩

public theorem verify : Expected.claim := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, by decide, ?_,
    ⟨0, Captured.body_0, rfl, by decide, fun args hV => ?_⟩,
    ⟨1, Captured.body_1, rfl, by decide, fun args hV => ?_⟩,
    ⟨2, Captured.body_2, rfl, by decide, fun args hV => ?_⟩⟩
  · intro defId body hFound
    match defId with
    | 0 =>
      have e : Captured.body_0 = body := Option.some.inj hFound
      subst e
      exact ⟨hFound, by decide, fun args hV _ => let ⟨_, _, _, _, _, _, _, h⟩ := counts_args hV; h.1⟩
    | 1 =>
      have e : Captured.body_1 = body := Option.some.inj hFound
      subst e
      exact ⟨hFound, by decide, fun args hV _ => let ⟨_, _, _, _, h⟩ := ends_args hV; h.1⟩
    | 2 =>
      have e : Captured.body_2 = body := Option.some.inj hFound
      subst e
      exact ⟨hFound, by decide, fun args hV _ => let ⟨_, _, _, _, _, h⟩ := starts_args hV; h.1⟩
    | _ + 3 => cases hFound
  · let ⟨_, _, _, _, _, _, e, h⟩ := counts_args hV
    subst e
    exact h
  · let ⟨_, _, _, e, h⟩ := ends_args hV
    subst e
    exact h
  · let ⟨_, _, _, _, e, h⟩ := starts_args hV
    subst e
    exact h

end Proof
