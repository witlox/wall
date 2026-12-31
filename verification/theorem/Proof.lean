/-
  Proofs of the claims in `Statement.lean`, and small machines that show
  the claims are not empty and that each rule is needed.
-/
import Statement

namespace Wall

/-! ## The rules are kept -/

theorem holds_ne_free {o : Owner} {u : BrickId} (h : o.holds u = true) : o ≠ .free := by
  intro e; rw [e] at h; exact Bool.noConfusion h

theorem release_holds {m : Machine} {f : Frame} {u w : BrickId} (hne : w ≠ u)
    (hm : m.maps w f = true) (h : (m.owner f).holds w = true) :
    (ownerAfterStop m u f).holds w = true := by
  unfold ownerAfterStop
  cases ho : m.owner f with
  | free => rw [ho] at h; exact h
  | monitor => rw [ho] at h; exact h
  | brick v =>
    rw [ho] at h
    have hv : v = w := of_decide_eq_true h
    subst hv
    simp [Owner.holds, hne]
  | chan a b =>
    rw [ho] at h
    simp only [Owner.holds, Bool.or_eq_true, decide_eq_true_eq] at h
    cases h with
    | inl ha =>
      subst ha
      by_cases hb : b = u <;> simp [Owner.holds, hne, hb, hm]
    | inr hb =>
      subst hb
      by_cases ha : a = u <;> simp [Owner.holds, hne, ha, hm]

/-- A new brick holds what it gets. -/
theorem gets_holds {m : Machine} {r : Request} (a : Admit m r) {u : BrickId} {f : Frame}
    (hg : r.gets m u f = true) : ((start m r).owner f).holds u = true := by
  simp only [Request.gets, Bool.or_eq_true, Bool.and_eq_true] at hg
  simp only [start]
  cases hg with
  | inl h => rw [ite_eq_right (holds_ne_free h)]; exact h
  | inr h =>
    have hf : r.grant f = .free := by
      by_cases hf : r.grant f = .free
      · exact hf
      · exact absurd (a.onlyFree f hf) (holds_ne_free h.2)
    rw [ite_eq_left hf]; exact h.2

theorem wf_write {m : Machine} (h : WF m) {u : BrickId} {f : Frame} {x : Nat}
    (hm : m.maps u f = true) : WF (write m f x) where
  mapped := h.mapped
  dma := h.dma
  wiped g hg := by
    have hne : g ≠ f := by
      intro e; subst e; exact holds_ne_free (h.mapped u g hm) hg
    simp only [write, hne, ite_false]
    exact h.wiped g hg

theorem wf_start {m : Machine} (h : WF m) {r : Request} (a : Admit m r) :
    WF (start m r) where
  mapped u f hm := by
    simp only [start] at hm ⊢
    by_cases hn : r.isNew u = true
    · rw [ite_eq_left hn] at hm
      exact gets_holds a hm
    · rw [ite_eq_right hn] at hm
      have ho := h.mapped u f hm
      by_cases hg : r.grant f = .free
      · rw [ite_eq_left hg]; exact ho
      · exact absurd (a.onlyFree f hg) (holds_ne_free ho)
  dma d f hd := by
    simp only [start] at hd ⊢
    cases hr : r.devs d with
    | some u =>
      rw [hr] at hd
      exact ⟨u, rfl, by rw [ite_eq_left (a.devNew d u hr).1]; exact hd⟩
    | none =>
      rw [hr] at hd
      let ⟨u, hu, hm⟩ := h.dma d f hd
      refine ⟨u, hu, ?_⟩
      by_cases hn : r.isNew u = true
      · exact absurd hu (a.idle u hn d)
      · rw [ite_eq_right hn]; exact hm
  wiped f hf := by
    simp only [start] at hf ⊢
    by_cases hg : r.grant f = .free
    · rw [ite_eq_left hg] at hf; exact h.wiped f hf
    · rw [ite_eq_right hg] at hf; exact absurd hf hg

theorem wf_stop {m : Machine} (h : WF m) (u : BrickId) : WF (stop m u) where
  mapped w f hm := by
    simp only [stop] at hm ⊢
    by_cases hw : w = u
    · rw [ite_eq_left hw] at hm; exact Bool.noConfusion hm
    · rw [ite_eq_right hw] at hm; exact release_holds hw hm (h.mapped w f hm)
  dma d f hd := by
    simp only [stop] at hd ⊢
    by_cases hu : m.dev d = some u
    · rw [ite_eq_left hu] at hd; exact Bool.noConfusion hd
    · rw [ite_eq_right hu] at hd
      let ⟨w, hw, hm⟩ := h.dma d f hd
      have hne : w ≠ u := by intro e; subst e; exact hu hw
      exact ⟨w, by rw [ite_eq_right hu]; exact hw, by rw [ite_eq_right hne]; exact hm⟩
  wiped f hf := by
    simp only [stop] at hf ⊢
    rw [ite_eq_left hf]

/-- I-M1, I-D1 and I-R1 survive every step. -/
theorem wf_step {m m' : Machine} {a : Action} (h : WF m) (s : Step m a m') : WF m' := by
  cases s with
  | cpu hm => exact wf_write h hm
  | device hd => let ⟨_, _, hm⟩ := h.dma _ _ hd; exact wf_write h hm
  | start ha => exact wf_start h ha
  | stop => exact wf_stop h _

/-! ## The claims hold -/

theorem shared_is_connected {m : Machine} (h : WF m) {u v : BrickId} {f : Frame}
    (hne : u ≠ v) (hu : m.maps u f = true) (hv : m.maps v f = true) : Connected m u v := by
  have h1 := h.mapped u f hu
  have h2 := h.mapped v f hv
  refine ⟨f, ?_⟩
  cases ho : m.owner f with
  | free => rw [ho] at h1; exact Bool.noConfusion h1
  | monitor => rw [ho] at h1; exact Bool.noConfusion h1
  | brick w =>
    rw [ho] at h1 h2
    exact absurd ((of_decide_eq_true h1).symm.trans (of_decide_eq_true h2)) hne
  | chan a b =>
    rw [ho] at h1 h2
    simp only [Owner.holds, Bool.or_eq_true, decide_eq_true_eq] at h1 h2
    cases h1 with
    | inl e1 => cases h2 with
      | inl e2 => exact absurd (e1.symm.trans e2) hne
      | inr e2 => subst e1; subst e2; exact Or.inl rfl
    | inr e1 => cases h2 with
      | inl e2 => subst e1; subst e2; exact Or.inr rfl
      | inr e2 => exact absurd (e1.symm.trans e2) hne

theorem write_foreign {m : Machine} (h : WF m) {u v : BrickId} {f : Frame} {x : Nat}
    (hm : m.maps u f = true) (hf : u ≠ v ∧ ¬ Connected m u v) :
    SameView v m (write m f x) := by
  refine ⟨fun _ => rfl, fun g hg => ?_⟩
  have hne : g ≠ f := by
    intro e; subst e; exact hf.2 (shared_is_connected h hf.1 hm hg)
  simp only [write, hne, ite_false]

/-- (M) and (D), one step. -/
theorem step_foreign {m m' : Machine} {a : Action} {v : BrickId} (h : WF m)
    (s : Step m a m') (hf : Foreign m v a) : SameView v m m' := by
  cases s with
  | cpu hm => exact write_foreign h hm hf
  | device hd =>
    let ⟨u, hu, hm⟩ := h.dma _ _ hd
    exact write_foreign h hm (hf u hu)
  | @start r _ =>
    have hv : r.isNew v = false := hf
    exact ⟨fun f => by simp only [start, hv]; rfl, fun _ _ => rfl⟩
  | @stop u =>
    have hne : v ≠ u := fun e => hf e.symm
    refine ⟨fun f => by simp only [stop, hne, ite_false], fun f hv => ?_⟩
    have := holds_ne_free (release_holds (u := u) hne hv (h.mapped v f hv))
    simp only [stop, this, ite_false]

theorem isolation : Isolation := by
  intro v m m' h r
  induction r with
  | nil => exact ⟨h, fun _ => rfl, fun _ _ => rfl⟩
  | cons s hf _ ih =>
    have h1 := step_foreign h s hf
    have h2 := ih (wf_step h s)
    exact ⟨h2.1, fun f => (h2.2.1 f).trans (h1.1 f),
      fun f hm => (h2.2.2 f ((h1.1 f).trans hm)).trans (h1.2 f hm)⟩

theorem no_residue : NoResidue := by
  intro m r u f h a hn hm
  simp only [start, hn, ite_true, Request.gets, Bool.or_eq_true, Bool.and_eq_true] at hm ⊢
  cases hm with
  | inl hg => exact Or.inl (h.wiped f (a.onlyFree f (holds_ne_free hg)))
  | inr hj =>
    refine Or.inr ?_
    let ⟨w, v, _, hv, ho⟩ := a.joinsOwn f hj.1
    have hne : v ≠ u := by
      intro e; subst e; rw [a.stopped v hn f] at hv; exact Bool.noConfusion hv
    have hu := hj.2
    cases ho with
    | inl ho =>
      rw [ho] at hu
      simp only [Owner.holds, Bool.or_eq_true, decide_eq_true_eq] at hu
      have e : w = u := hu.resolve_right hne
      subst e; exact ⟨v, hv, Or.inl ho⟩
    | inr ho =>
      rw [ho] at hu
      simp only [Owner.holds, Bool.or_eq_true, decide_eq_true_eq] at hu
      have e : w = u := hu.resolve_left hne
      subst e; exact ⟨v, hv, Or.inr ho⟩

theorem channel_survives : ChannelSurvives := by
  intro m u v f hne hv ho
  have key : ownerAfterStop m u f = m.owner f := by
    cases ho with
    | inl ho => simp [ownerAfterStop, ho, hne.symm, hv]
    | inr ho => simp [ownerAfterStop, ho, hne.symm, hv]
  have hnf : m.owner f ≠ .free := by
    cases ho with
    | inl ho => rw [ho]; exact Owner.noConfusion
    | inr ho => rw [ho]; exact Owner.noConfusion
  exact ⟨key, by simp only [stop, hne.symm, ite_false]; exact hv,
    by simp only [stop, key, hnf, ite_false]⟩

theorem envelope_never_grows : EnvelopeNeverGrows := by
  intro m m' a u f s running hm
  cases s with
  | cpu _ => exact hm
  | device _ => exact hm
  | @start r ha =>
    simp only [start] at hm
    by_cases hn : r.isNew u = true
    · let ⟨g, hg⟩ := running
      rw [ha.stopped u hn g] at hg; exact Bool.noConfusion hg
    · rw [ite_eq_right hn] at hm; exact hm
  | @stop w =>
    simp only [stop] at hm
    by_cases hw : u = w
    · rw [ite_eq_left hw] at hm; exact Bool.noConfusion hm
    · rw [ite_eq_right hw] at hm; exact hm

/-! ## The theorem says something -/

/-- Brick 1 holds frame 1, brick 2 frame 2, they share frame 3. Brick 9 holds
    frame 9 and device 0, and has no channel. -/
def small : Machine where
  mem f := if f = 9 then 42 else 0
  owner f := if f = 0 then .monitor else if f = 1 then .brick 1 else if f = 2 then .brick 2
    else if f = 3 then .chan 1 2 else if f = 9 then .brick 9 else .free
  maps u f := (if f = 1 then Owner.brick 1 else if f = 2 then .brick 2
    else if f = 3 then .chan 1 2 else if f = 9 then .brick 9 else .free).holds u
  dev d := if d = 0 then some 9 else none
  dma d f := decide (d = 0) && decide (f = 9)

theorem example_wf : WF small where
  mapped u f h := by
    simp only [small] at h ⊢
    by_cases h0 : f = 0
    · subst h0; exact Bool.noConfusion h
    · rw [ite_eq_right h0]; exact h
  dma d f h := by
    simp only [small, Bool.and_eq_true, decide_eq_true_eq] at h
    obtain ⟨hd, hf⟩ := h
    subst hd; subst hf
    exact ⟨9, rfl, rfl⟩
  wiped f h := by
    simp only [small] at h ⊢
    by_cases h9 : f = 9
    · subst h9; exact Owner.noConfusion h
    · rw [ite_eq_right h9]

/-- Brick 2 can act, and brick 9 does not notice. -/
theorem isolation_nonvacuous :
    ∃ m', Step small (.cpu 2 2 7) m' ∧ m'.mem 2 = 7 ∧ SameView 9 small m' :=
  have s : Step small (.cpu 2 2 7) (write small 2 7) := .cpu (by decide)
  ⟨_, s, rfl, step_foreign example_wf s
    ⟨by decide, fun ⟨f, h⟩ => by
      simp only [small] at h
      repeat' split at h
      all_goals simp at h⟩⟩

/-- The same machine with one wrong table entry: brick 2 also maps frame 9. -/
def broken : Machine :=
  { small with maps := fun u f => small.maps u f || (decide (u = 2) && decide (f = 9)) }

/-- I-M1 is needed: one wrong entry, and the theorem's conclusion is false. -/
theorem mapped_is_needed :
    ∃ m', Step broken (.cpu 2 9 7) m' ∧ ¬ SameView 9 broken m' :=
  ⟨write broken 9 7, .cpu (by decide), fun h => absurd (h.2 9 (by decide)) (by decide)⟩

/-- The same machine with the device let loose on frame 1. -/
def looseDevice : Machine :=
  { small with dma := fun d f => small.dma d f || (decide (d = 0) && decide (f = 1)) }

/-- I-D1 is needed: without the IOMMU rule a device breaks isolation. -/
theorem dma_is_needed :
    ∃ m', Step looseDevice (.device 0 1 7) m' ∧ ¬ SameView 1 looseDevice m' :=
  ⟨write looseDevice 1 7, .device (by decide), fun h => absurd (h.2 1 (by decide)) (by decide)⟩

/-- The same machine, but free frame 5 still holds the last user's data. -/
def notWiped : Machine := { small with mem := fun f => if f = 5 then 13 else small.mem f }

/-- Brick 7 asks for frame 5. -/
def askFive : Request where
  isNew u := decide (u = 7)
  grant f := if f = 5 then .brick 7 else .free
  joins _ := false
  devs _ := none

/-- I-R1 is needed: without wiping, the new brick reads what was left. -/
theorem wiped_is_needed :
    (start notWiped askFive).maps 7 5 = true ∧ (start notWiped askFive).mem 5 = 13 :=
  ⟨by decide, by decide⟩

/-- A new brick 1 that gets frame 5 and joins the channel in frame 3. -/
def nextOne : Request where
  isNew u := decide (u = 1)
  grant f := if f = 5 then .brick 1 else .free
  joins f := decide (f = 3)
  devs _ := none

/-- Brick 1 is replaced while brick 2 keeps running, and the two are connected again. -/
theorem replacement_joins :
    Admit (stop small 1) nextOne ∧
      (start (stop small 1) nextOne).maps 1 3 = true ∧
      (start (stop small 1) nextOne).maps 2 3 = true ∧
      (start (stop small 1) nextOne).maps 1 1 = false := by
  refine ⟨?_, by decide, by decide, by decide⟩
  constructor
  · intro u hu f
    have : u = 1 := of_decide_eq_true hu
    subst this; rfl
  · intro u hu d
    have : u = 1 := of_decide_eq_true hu
    subst this
    by_cases hd : d = 0 <;> simp [stop, small, hd]
  · intro f hf
    by_cases h5 : f = 5
    · subst h5; rfl
    · simp [nextOne, h5] at hf
  · intro f u hu
    by_cases h5 : f = 5
    · subst h5
      have : 1 = u := of_decide_eq_true hu
      subst this; rfl
    · simp [nextOne, h5, Owner.holds] at hu
  · intro f hf
    have : f = 3 := of_decide_eq_true hf
    subst this
    exact ⟨1, 2, rfl, by decide, Or.inl (by decide)⟩
  · intro d u h; exact absurd h (by simp [nextOne])

/-- Someone who is no end of that channel: brick 7 asks to join frame 3. -/
def intruder : Request where
  isNew u := decide (u = 7)
  grant _ := .free
  joins f := decide (f = 3)
  devs _ := none

/-- I-C4 refuses it. -/
theorem stranger_is_refused : ¬ Admit (stop small 1) intruder := by
  intro a
  let ⟨u, v, hu, _, ho⟩ := a.joinsOwn 3 rfl
  have hu : u = 7 := of_decide_eq_true hu
  subst hu
  have he : (stop small 1).owner 3 = .chan 1 2 := by decide
  rw [he] at ho
  simp at ho

end Wall
