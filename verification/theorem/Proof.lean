/-
  Proofs of the claims in `Statement.lean`, and small machines that show
  the claims are not empty and that each rule is needed.
-/
import Statement

namespace Wall

/-! ## The rules are kept -/

theorem holds_ne_free {o : Owner} {u : BrickId} (h : o.holds u = true) : o ≠ .free := by
  intro e; rw [e] at h; exact Bool.noConfusion h

theorem holds_ne_handover {o : Owner} {u : BrickId} (h : o.holds u = true) : o ≠ .handover := by
  intro e; rw [e] at h; exact Bool.noConfusion h

/-- A frame that some brick holds is not handed out. -/
theorem held_is_not_granted {m : Machine} {r : Request} (a : Admit m r) {u : BrickId} {f : Frame}
    (h : (m.owner f).holds u = true) : r.grant f = .free := by
  by_cases hf : r.grant f = .free
  · exact hf
  · exact (a.onlyUnheld f hf).elim (fun e => absurd e (holds_ne_free h))
      (fun e => absurd e (holds_ne_handover h))

theorem release_holds {m : Machine} {f : Frame} {u w : BrickId} {left : Frame → Bool} (hne : w ≠ u)
    (hm : m.maps w f = true) (h : (m.owner f).holds w = true) :
    (ownerAfterStop m u left f).holds w = true := by
  unfold ownerAfterStop
  cases ho : m.owner f with
  | free => rw [ho] at h; exact h
  | monitor => rw [ho] at h; exact h
  | handover => rw [ho] at h; exact h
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
    rw [ite_eq_left (held_is_not_granted a h.2), ite_eq_right (holds_ne_handover h.2)]
    exact h.2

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
      rw [ite_eq_left (held_is_not_granted a ho), ite_eq_right (holds_ne_handover ho)]
      exact ho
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
    · rw [ite_eq_left hg] at hf
      by_cases hh : m.owner f = .handover
      · rw [ite_eq_left ⟨hg, hh⟩]
      · rw [ite_eq_right hh] at hf
        rw [ite_eq_right (fun e => hh e.2)]; exact h.wiped f hf
    · rw [ite_eq_right hg] at hf; exact absurd hf hg

theorem wf_stop {m : Machine} (h : WF m) (u : BrickId) (left : Frame → Bool) :
    WF (stop m u left) where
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

/-- A frame that some brick holds is not one the monitor may fill. -/
theorem held_is_not_filled {m : Machine} {into : Frame → Bool}
    (hi : ∀ f, into f = true → m.owner f = .free ∨ m.owner f = .handover) {u : BrickId} {f : Frame}
    (h : (m.owner f).holds u = true) : ¬ into f = true := fun e =>
  (hi f e).elim (fun e => absurd e (holds_ne_free h)) (fun e => absurd e (holds_ne_handover h))

theorem wf_place {m : Machine} (h : WF m) {into : Frame → Bool} {what : Frame → Nat}
    (hi : ∀ f, into f = true → m.owner f = .free ∨ m.owner f = .handover) :
    WF (place m into what) where
  mapped u f hm := by
    have ho := h.mapped u f hm
    simp only [place]; rw [ite_eq_right (held_is_not_filled hi ho)]; exact ho
  dma := h.dma
  wiped f hf := by
    simp only [place] at hf ⊢
    by_cases e : into f = true
    · rw [ite_eq_left e] at hf; exact Owner.noConfusion hf
    · rw [ite_eq_right e] at hf ⊢; exact h.wiped f hf

/-- I-M1, I-D1 and I-R1 survive every step. -/
theorem wf_step {m m' : Machine} {a : Action} (h : WF m) (s : Step m a m') : WF m' := by
  cases s with
  | cpu hm => exact wf_write h hm
  | device hd => let ⟨_, _, hm⟩ := h.dma _ _ hd; exact wf_write h hm
  | start ha => exact wf_start h ha
  | stop => exact wf_stop h _ _
  | place hi => exact wf_place h hi

/-! ## The claims hold -/

theorem shared_is_connected {m : Machine} (h : WF m) {u v : BrickId} {f : Frame}
    (hne : u ≠ v) (hu : m.maps u f = true) (hv : m.maps v f = true) : Connected m u v := by
  have h1 := h.mapped u f hu
  have h2 := h.mapped v f hv
  refine ⟨f, hu, hv, ?_⟩
  cases ho : m.owner f with
  | free => rw [ho] at h1; exact Bool.noConfusion h1
  | monitor => rw [ho] at h1; exact Bool.noConfusion h1
  | handover => rw [ho] at h1; exact Bool.noConfusion h1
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
    refine ⟨fun f => by simp only [start, hv]; rfl, fun f hm => ?_⟩
    simp only [start]
    rw [ite_eq_right (fun e => holds_ne_handover (h.mapped v f hm) e.2)]
  | @stop u left =>
    have hne : v ≠ u := fun e => hf e.symm
    refine ⟨fun f => by simp only [stop, hne, ite_false], fun f hv => ?_⟩
    have := holds_ne_free (release_holds (u := u) (left := left) hne hv (h.mapped v f hv))
    simp only [stop, this, ite_false]
  | place hi =>
    refine ⟨fun _ => rfl, fun f hv => ?_⟩
    simp only [place]; rw [ite_eq_right (held_is_not_filled hi (h.mapped v f hv))]

theorem isolation : Isolation := by
  intro v m m' h r
  induction r with
  | nil => exact ⟨h, fun _ => rfl, fun _ _ => rfl⟩
  | cons s hf _ ih =>
    have h1 := step_foreign h s hf
    have h2 := ih (wf_step h s)
    exact ⟨h2.1, fun f => (h2.2.1 f).trans (h1.1 f),
      fun f hm => (h2.2.2 f ((h1.1 f).trans hm)).trans (h1.2 f hm)⟩

theorem rules_kept : RulesKept := fun _ _ _ h s => wf_step h s

/-- After boot: some memory is the monitor's, the rest is free and blank, no brick runs
    and no device reaches anything. The monitor has to bring the machine there (I-R5). -/
def bare (mine : Frame → Bool) (mem : Frame → Nat) : Machine where
  mem f := if mine f = true then mem f else 0
  owner f := if mine f = true then .monitor else .free
  maps _ _ := false
  dev _ := none
  dma _ _ := false

/-- I-R5. The rules hold at the first start. -/
theorem boot_is_wf (mine : Frame → Bool) (mem : Frame → Nat) : WF (bare mine mem) where
  mapped _ _ h := Bool.noConfusion h
  dma _ _ h := Bool.noConfusion h
  wiped f h := by
    simp only [bare] at h ⊢
    by_cases e : mine f = true
    · rw [ite_eq_left e] at h; exact Owner.noConfusion h
    · rw [ite_eq_right e]

theorem own_is_not_theirs {m : Machine} (h : WF m) {u v : BrickId} {f : Frame} (hne : u ≠ v)
    (ho : m.owner f = .brick v) : ¬ m.maps u f = true := fun hm => by
  have := h.mapped u f hm
  rw [ho] at this
  exact hne (of_decide_eq_true this).symm

theorem private_kept : PrivateKept := by
  intro m m' a v f h s hb ho
  have hv : (m.owner f).holds v = true := by rw [ho]; exact decide_eq_true rfl
  cases s with
  | @cpu u g x hm =>
    refine ⟨ho, rfl, ?_⟩
    have : f ≠ g := fun e => own_is_not_theirs h hb ho (e ▸ hm)
    simp only [write, this, ite_false]
  | @device d g x hd =>
    let ⟨u, hu, hm⟩ := h.dma _ _ hd
    have hne : u ≠ v := fun e => hb (e ▸ hu)
    refine ⟨ho, rfl, ?_⟩
    have : f ≠ g := fun e => own_is_not_theirs h hne ho (e ▸ hm)
    simp only [write, this, ite_false]
  | @start r a =>
    have hn : r.isNew v = false := hb
    have hg := held_is_not_granted a hv
    simp [start, hg, hn, ho]
  | @stop u left =>
    have hne : v ≠ u := fun e => hb e.symm
    simp [stop, ownerAfterStop, ho, hne]
  | place hi =>
    have hn := held_is_not_filled hi hv
    simp [place, hn, ho]

theorem devices_kept : DevicesKept := by
  intro m m' a v d s hb hd
  cases s with
  | cpu _ => exact ⟨hd, fun _ => rfl⟩
  | device _ => exact ⟨hd, fun _ => rfl⟩
  | @start r a =>
    have hr : r.devs d = none := by
      cases e : r.devs d with
      | none => rfl
      | some u => have := (a.devNew d u e).2; rw [hd] at this; exact nomatch this
    simp [start, hr, hd]
  | @stop u left =>
    have hne : v ≠ u := fun e => hb e.symm
    simp [stop, hd, hne]
  | place _ => exact ⟨hd, fun _ => rfl⟩

theorem only_missing_end_joins : OnlyMissingEndJoins := by
  intro m r u f h a hn hj hm
  let ⟨w, v, _, hv, ho⟩ := a.joinsOwn f hj
  have hold : (m.owner f).holds v = true := h.mapped v f hv
  have hne : v ≠ u := by
    intro e; subst e; rw [a.stopped v hn f] at hv; exact Bool.noConfusion hv
  have hu : (m.owner f).holds u = true := by
    simp only [start, hn, ite_true, Request.gets, held_is_not_granted a hold, hj, Bool.true_and,
      Owner.holds, Bool.false_or] at hm
    exact hm
  refine ⟨v, hne, hv, ?_⟩
  cases ho with
  | inl ho =>
    rw [ho] at hu
    simp only [Owner.holds, Bool.or_eq_true, decide_eq_true_eq] at hu
    exact Or.inl (by rw [ho, hu.resolve_right hne])
  | inr ho =>
    rw [ho] at hu
    simp only [Owner.holds, Bool.or_eq_true, decide_eq_true_eq] at hu
    exact Or.inr (by rw [ho, hu.resolve_left hne])

theorem no_residue : NoResidue := by
  intro m r u f h a hn hm
  simp only [start, hn, ite_true, Request.gets, Bool.or_eq_true, Bool.and_eq_true] at hm ⊢
  cases hm with
  | inl hg =>
    have hf := holds_ne_free hg
    refine Or.inl ?_
    rw [ite_eq_right (fun e => hf e.1)]
    exact (a.onlyUnheld f hf).elim
      (fun e => (h.wiped f e).trans (a.blank f hf e).symm) (a.checked f hf)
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
  intro m u v left f hne hv ho
  have key : ownerAfterStop m u left f = m.owner f := by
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
  | @stop w _ =>
    simp only [stop] at hm
    by_cases hw : u = w
    · rw [ite_eq_left hw] at hm; exact Bool.noConfusion hm
    · rw [ite_eq_right hw] at hm; exact hm
  | place _ => exact hm

/-- I-R3. What was handed over is out of reach of every brick and every device, so none
    of them can change it between the check and the start. -/
theorem handover_out_of_reach {m : Machine} (h : WF m) {f : Frame} (ho : m.owner f = .handover) :
    (∀ u, m.maps u f = false) ∧ (∀ d, m.dma d f = false) := by
  have hm : ∀ u, m.maps u f = false := by
    intro u
    cases e : m.maps u f with
    | false => rfl
    | true => exact absurd ho (holds_ne_handover (h.mapped u f e))
  refine ⟨hm, fun d => ?_⟩
  cases e : m.dma d f with
  | false => rfl
  | true => let ⟨u, _, hu⟩ := h.dma d f e; rw [hm u] at hu; exact Bool.noConfusion hu

/-- I-R3. A start leaves nothing handed over that it did not use. -/
theorem unused_is_wiped {m : Machine} {r : Request} {f : Frame} (ho : m.owner f = .handover)
    (hg : r.grant f = .free) : (start m r).owner f = .free ∧ (start m r).mem f = 0 := by
  simp [start, ho, hg]

/-! ## A brick can be started again alone (I-S8), which I-S6 needs -/

/-- Brick `u` has ended and left whatever it liked. The monitor fills all memory that
    was `u`'s own with what the last accepted plan says, `prog`. -/
def refilled (m : Machine) (u : BrickId) (left : Frame → Bool) (prog : Frame → Nat) : Machine :=
  place (stop m u left) (fun f => decide (m.owner f = .brick u)) prog

/-- The request that starts `u` again, alone: its own memory with `prog` in it, its
    devices, and the channels it had whose other end still runs. A channel its last plan
    did not give it stays closed, even when it carries the brick's name. -/
def again (m : Machine) (u : BrickId) (prog : Frame → Nat) : Request where
  isNew w := decide (w = u)
  grant f := if m.owner f = .brick u then .brick u else .free
  image := prog
  joins f := m.maps u f && (ownerAfterStop m u (fun _ => false) f).holds u
  devs d := if m.dev d = some u then some u else none

theorem after_stop_same {m : Machine} {u : BrickId} {left : Frame → Bool} {f : Frame}
    (h : m.owner f ≠ .brick u) :
    ownerAfterStop m u left f = ownerAfterStop m u (fun _ => false) f := by
  unfold ownerAfterStop
  cases ho : m.owner f with
  | brick w =>
    have hw : w ≠ u := fun e => h (by rw [ho, e])
    simp only [hw, ite_false]
  | _ => rfl

theorem own_is_filled {m : Machine} {u : BrickId} {left : Frame → Bool} {prog : Frame → Nat} {f : Frame}
    (h : m.owner f = .brick u) :
    (refilled m u left prog).owner f = .handover ∧ (refilled m u left prog).mem f = prog f := by
  simp [refilled, place, h]

theorem other_is_not_filled {m : Machine} {u : BrickId} {left : Frame → Bool} {prog : Frame → Nat}
    {f : Frame} (h : m.owner f ≠ .brick u) :
    (refilled m u left prog).owner f = ownerAfterStop m u (fun _ => false) f := by
  simp only [refilled, place, stop, h, decide_false, Bool.false_eq_true, ite_false]
  exact after_stop_same h

/-- What `u` still holds after it stopped is a channel whose other end runs. -/
theorem still_held {m : Machine} {u : BrickId} {f : Frame}
    (h : (ownerAfterStop m u (fun _ => false) f).holds u = true) :
    m.owner f ≠ .brick u ∧ ∃ v, v ≠ u ∧ m.maps v f = true ∧
      (ownerAfterStop m u (fun _ => false) f = .chan u v ∨
       ownerAfterStop m u (fun _ => false) f = .chan v u) := by
  unfold ownerAfterStop at h ⊢
  cases ho : m.owner f with
  | free => rw [ho] at h; exact Bool.noConfusion h
  | monitor => rw [ho] at h; exact Bool.noConfusion h
  | handover => rw [ho] at h; exact Bool.noConfusion h
  | brick w =>
    rw [ho] at h
    by_cases hw : w = u
    · simp [hw, Owner.holds] at h
    · simp [hw, Owner.holds] at h
  | chan a b =>
    rw [ho] at h
    refine ⟨Owner.noConfusion, ?_⟩
    by_cases ha : a = u
    · by_cases hb : b ≠ u ∧ m.maps b f = true
      · exact ⟨b, hb.1, hb.2, Or.inl (by simp [ha, hb])⟩
      · simp only [ha, ite_true, hb, ite_false] at h; exact Bool.noConfusion h
    · by_cases hb : b = u
      · by_cases hm : m.maps a f = true
        · exact ⟨a, ha, hm, Or.inr (by simp [ha, hb, hm])⟩
        · simp [ha, hb, hm, Owner.holds] at h
      · simp [ha, hb, Owner.holds] at h

/-- I-S8. Whatever `u` left behind, and whoever has ended before it, the request that
    starts `u` again alone is accepted, as long as nothing else starts or stops in
    between (I-F5). -/
theorem comes_back (m : Machine) (u : BrickId) (left : Frame → Bool)
    (prog : Frame → Nat) : Admit (refilled m u left prog) (again m u prog) where
  stopped w hw f := by
    have e : w = u := of_decide_eq_true hw
    subst e; simp [refilled, place, stop]
  idle w hw d := by
    have e : w = u := of_decide_eq_true hw
    subst e
    simp only [refilled, place, stop]
    by_cases hd : m.dev d = some w
    · rw [ite_eq_left hd]; exact fun e => nomatch e
    · rw [ite_eq_right hd]; exact hd
  onlyUnheld f hf := by
    by_cases ho : m.owner f = .brick u
    · exact Or.inr (own_is_filled ho).1
    · simp [again, ho] at hf
  blank f hf hfree := by
    by_cases ho : m.owner f = .brick u
    · rw [(own_is_filled ho).1] at hfree; exact Owner.noConfusion hfree
    · simp [again, ho] at hf
  checked f hf _ := by
    by_cases ho : m.owner f = .brick u
    · exact (own_is_filled ho).2
    · simp [again, ho] at hf
  onlyNew f w hw := by
    by_cases ho : m.owner f = .brick u
    · simp only [again, ho, ite_true] at hw ⊢
      have e : u = w := Owner.brick.inj hw
      exact decide_eq_true e.symm
    · simp only [again, ho, ite_false] at hw; exact Owner.noConfusion hw
  oneEndNew f a b hc := by
    by_cases ho : m.owner f = .brick u <;> simp [again, ho] at hc
  othersAbsent f w hw := by
    by_cases ho : m.owner f = .brick u
    · simp only [again, ho, ite_true] at hw ⊢
      have e : u = w := of_decide_eq_true hw
      exact Or.inl (decide_eq_true e.symm)
    · simp only [again, ho, ite_false] at hw; exact Bool.noConfusion hw
  toBrick f hf := by
    by_cases ho : m.owner f = .brick u
    · exact ⟨u, by simp [again, ho, Owner.holds]⟩
    · simp [again, ho] at hf
  twoEnds f a b hc := by
    by_cases ho : m.owner f = .brick u <;> simp [again, ho] at hc
  joinsOwn f hj := by
    simp only [again, Bool.and_eq_true] at hj
    let ⟨ho, v, hv, hm, hc⟩ := still_held hj.2
    refine ⟨u, v, decide_eq_true rfl, ?_, ?_⟩
    · simp only [refilled, place, stop]; rw [ite_eq_right hv]; exact hm
    · rw [other_is_not_filled ho]; exact hc
  devNew d w hd := by
    simp only [again] at hd ⊢
    by_cases hu : m.dev d = some u
    · rw [ite_eq_left hu] at hd
      have e : u = w := Option.some.inj hd
      exact ⟨decide_eq_true e.symm, by simp [refilled, place, stop, hu]⟩
    · rw [ite_eq_right hu] at hd; exact nomatch hd

/-- I-S8. And it gets back its memory with the program in it, its devices, and each
    channel whose other end still runs. -/
theorem comes_back_whole (m : Machine) (h : WF m) (u : BrickId) (left : Frame → Bool)
    (prog : Frame → Nat) :
    (∀ f, m.owner f = .brick u →
      (start (refilled m u left prog) (again m u prog)).maps u f = true ∧
      (start (refilled m u left prog) (again m u prog)).mem f = prog f) ∧
    (∀ d, m.dev d = some u → (start (refilled m u left prog) (again m u prog)).dev d = some u) ∧
    (∀ f v, v ≠ u → m.maps v f = true → m.maps u f = true →
      (start (refilled m u left prog) (again m u prog)).maps u f = true) := by
  refine ⟨fun f ho => ⟨?_, ?_⟩, fun d hd => ?_, fun f v hv hm hu => ?_⟩
  · simp [start, again, Request.gets, ho, Owner.holds]
  · have hg : (again m u prog).grant f ≠ .free := by simp [again, ho]
    simp only [start]; rw [ite_eq_right (fun e => hg e.1)]; exact (own_is_filled ho).2
  · simp [start, again, hd]
  · have ho : m.owner f ≠ .brick u := by
      intro e; have := h.mapped v f hm; rw [e] at this
      exact hv (of_decide_eq_true this).symm
    have key : (ownerAfterStop m u (fun _ => false) f).holds u = true := by
      have hu' := h.mapped u f hu
      have hv' := h.mapped v f hm
      unfold ownerAfterStop
      cases e : m.owner f with
      | free => rw [e] at hu'; exact Bool.noConfusion hu'
      | monitor => rw [e] at hu'; exact Bool.noConfusion hu'
      | handover => rw [e] at hu'; exact Bool.noConfusion hu'
      | brick w => rw [e] at hu'; exact absurd (by rw [e, of_decide_eq_true hu']) ho
      | chan a b =>
        rw [e] at hu' hv'
        simp only [Owner.holds, Bool.or_eq_true, decide_eq_true_eq] at hu' hv'
        cases hu' with
        | inl ha =>
          have hb : b = v := hv'.resolve_left (fun x => hv (x.symm.trans ha))
          subst ha; subst hb; simp [hv, hm, Owner.holds]
        | inr hb =>
          have ha : a = v := hv'.resolve_right (fun x => hv (x.symm.trans hb))
          subst hb; subst ha; simp [hv, hm, Owner.holds]
    have hj : (again m u prog).joins f = true := by simp only [again, hu, key, Bool.and_self]
    simp only [start]
    rw [ite_eq_left (show (again m u prog).isNew u = true from decide_eq_true rfl)]
    simp only [Request.gets, hj, Bool.true_and, Bool.or_eq_true]
    exact Or.inr (by rw [other_is_not_filled ho]; exact key)

/-- I-S8. And it gets nothing more: only memory that was its own and channels it had. -/
theorem comes_back_with_no_more (m : Machine) (u : BrickId) (left : Frame → Bool)
    (prog : Frame → Nat) (f : Frame)
    (hm : (start (refilled m u left prog) (again m u prog)).maps u f = true) :
    m.owner f = .brick u ∨ m.maps u f = true := by
  by_cases ho : m.owner f = .brick u
  · exact Or.inl ho
  · refine Or.inr ?_
    simp only [start] at hm
    rw [ite_eq_left (show (again m u prog).isNew u = true from decide_eq_true rfl)] at hm
    simp only [Request.gets, again, ho, ite_false, Owner.holds, Bool.false_or, Bool.and_eq_true] at hm
    exact hm.1.1

/-- I-S8. The same for devices. -/
theorem comes_back_with_no_more_devices (m : Machine) (u : BrickId) (left : Frame → Bool)
    (prog : Frame → Nat) (d : DevId)
    (hd : (start (refilled m u left prog) (again m u prog)).dev d = some u) : m.dev d = some u := by
  by_cases h : m.dev d = some u
  · exact h
  · simp [start, refilled, place, stop, again, h] at hd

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
    ⟨by decide, fun ⟨f, _, _, h⟩ => by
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
  image _ := 0
  joins _ := false
  devs _ := none

/-- I-R1 is needed: without wiping, the new brick reads what was left. -/
theorem wiped_is_needed :
    (start notWiped askFive).maps 7 5 = true ∧ (start notWiped askFive).mem 5 = 13 :=
  ⟨by decide, by decide⟩

/-- A brick that leaves nothing behind when it stops. -/
def leavesNone : Frame → Bool := fun _ => false

/-- A new brick 1 that gets frame 5 and joins the channel in frame 3. -/
def nextOne : Request where
  isNew u := decide (u = 1)
  grant f := if f = 5 then .brick 1 else .free
  image _ := 0
  joins f := decide (f = 3)
  devs _ := none

/-- Brick 1 is replaced while brick 2 keeps running, and the two are connected again. -/
theorem replacement_joins :
    Admit (stop small 1 leavesNone) nextOne ∧
      (start (stop small 1 leavesNone) nextOne).maps 1 3 = true ∧
      (start (stop small 1 leavesNone) nextOne).maps 2 3 = true ∧
      (start (stop small 1 leavesNone) nextOne).maps 1 1 = false := by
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
    · subst h5; exact Or.inl rfl
    · simp [nextOne, h5] at hf
  · intro _ _ _; rfl
  · intro f hf ho
    by_cases h5 : f = 5
    · subst h5; exact absurd ho (by decide)
    · simp [nextOne, h5] at hf
  · intro f u hu
    by_cases h5 : f = 5
    · subst h5
      have : 1 = u := Owner.brick.inj hu
      subst this; rfl
    · simp [nextOne, h5] at hu
  · intro f a b hc
    by_cases h5 : f = 5 <;> simp [nextOne, h5] at hc
  · intro f u hu
    by_cases h5 : f = 5
    · subst h5; have : 1 = u := of_decide_eq_true hu; subst this; exact Or.inl rfl
    · simp [nextOne, h5, Owner.holds] at hu
  · intro f hf
    by_cases h5 : f = 5
    · subst h5; exact ⟨1, by decide⟩
    · simp [nextOne, h5] at hf
  · intro f a b hc
    by_cases h5 : f = 5 <;> simp [nextOne, h5] at hc
  · intro f hf
    have : f = 3 := of_decide_eq_true hf
    subst this
    exact ⟨1, 2, rfl, by decide, Or.inl (by decide)⟩
  · intro d u h; exact absurd h (by simp [nextOne])

/-- Someone who is no end of that channel: brick 7 asks to join frame 3. -/
def intruder : Request where
  isNew u := decide (u = 7)
  grant _ := .free
  image _ := 0
  joins f := decide (f = 3)
  devs _ := none

/-- I-C4 refuses it. -/
theorem stranger_is_refused : ¬ Admit (stop small 1 leavesNone) intruder := by
  intro a
  let ⟨u, v, hu, _, ho⟩ := a.joinsOwn 3 rfl
  have hu : u = 7 := of_decide_eq_true hu
  subst hu
  have he : (stop small 1 leavesNone).owner 3 = .chan 1 2 := by decide
  rw [he] at ho
  simp at ho

/-- Brick 9 stops and leaves frame 9, which holds 42, for the next brick. -/
def handed : Machine := stop small 9 (fun f => decide (f = 9))

/-- A plan for brick 7: frame 9 with program `x` in it, and frame 5, blank. -/
def planFor (x : Nat) : Request where
  isNew u := decide (u = 7)
  grant f := if f = 9 then .brick 7 else if f = 5 then .brick 7 else .free
  image f := if f = 9 then x else 0
  joins _ := false
  devs _ := none

/-- A brick can start with its program: the plan names 42, and 42 was handed over. -/
theorem program_arrives :
    Admit handed (planFor 42) ∧ (start handed (planFor 42)).maps 7 9 = true ∧
      (start handed (planFor 42)).mem 9 = 42 ∧ (start handed (planFor 42)).mem 5 = 0 := by
  refine ⟨?_, by decide, by decide, by decide⟩
  have only : ∀ f, (planFor 42).grant f ≠ .free → f = 9 ∨ f = 5 := by
    intro f hf
    by_cases h9 : f = 9
    · exact Or.inl h9
    · by_cases h5 : f = 5
      · exact Or.inr h5
      · simp [planFor, h9, h5] at hf
  constructor
  · intro u hu f
    have : u = 7 := of_decide_eq_true hu
    subst this
    simp only [handed, stop, small]
    repeat' split
    all_goals simp_all [Owner.holds]
  · intro u hu d
    have : u = 7 := of_decide_eq_true hu
    subst this
    by_cases hd : d = 0 <;> simp [handed, stop, small, hd]
  · intro f hf
    cases only f hf with
    | inl e => subst e; exact Or.inr (by decide)
    | inr e => subst e; exact Or.inl (by decide)
  · intro f hf ho
    cases only f hf with
    | inl e => subst e; exact absurd ho (by decide)
    | inr e => subst e; rfl
  · intro f hf ho
    cases only f hf with
    | inl e => subst e; decide
    | inr e => subst e; exact absurd ho (by decide)
  · intro f u hu
    cases only f (by rw [hu]; exact Owner.noConfusion) with
    | inl e => subst e; have : 7 = u := Owner.brick.inj hu; subst this; rfl
    | inr e => subst e; have : 7 = u := Owner.brick.inj hu; subst this; rfl
  · intro f a b hc
    by_cases h9 : f = 9 <;> by_cases h5 : f = 5 <;> simp [planFor, h9, h5] at hc
  · intro f u hu
    cases only f (holds_ne_free hu) with
    | inl e => subst e; have : 7 = u := of_decide_eq_true hu; subst this; exact Or.inl rfl
    | inr e => subst e; have : 7 = u := of_decide_eq_true hu; subst this; exact Or.inl rfl
  · intro f hf
    cases only f hf with
    | inl e => subst e; exact ⟨7, by decide⟩
    | inr e => subst e; exact ⟨7, by decide⟩
  · intro f a b hc
    by_cases h9 : f = 9 <;> by_cases h5 : f = 5 <;> simp [planFor, h9, h5] at hc
  · intro f hf; exact Bool.noConfusion hf
  · intro d u h; exact absurd h (by simp [planFor])

/-- I-R4 is needed. The plan names 41 and 42 was left: the check refuses it, and
    without the check the new brick would run what the old one chose. -/
theorem check_is_needed :
    ¬ Admit handed (planFor 41) ∧ (start handed (planFor 41)).maps 7 9 = true ∧
      (start handed (planFor 41)).mem 9 ≠ (planFor 41).image 9 :=
  ⟨fun a => absurd (a.checked 9 (by decide) (by decide)) (by decide), by decide, by decide⟩

theorem small_chan {f : Frame} {a b : BrickId} (h : small.owner f = .chan a b) : f = 3 := by
  simp only [small] at h
  repeat' split at h
  all_goals first | assumption | exact Owner.noConfusion h

/-- Brick 7 starts alone, with a channel in frame 5 whose other end, brick 8, is not there. -/
def keepsPlace : Request where
  isNew u := decide (u = 7)
  grant f := if f = 5 then .chan 7 8 else .free
  image _ := 0
  joins _ := false
  devs _ := none

/-- Later brick 8 starts and joins it. -/
def takesPlace : Request where
  isNew u := decide (u = 8)
  grant _ := .free
  image _ := 0
  joins f := decide (f = 5)
  devs _ := none

/-- A new brick 7 asks for a channel to brick 9, which runs and did not ask for it. -/
def forcesChannel : Request where
  isNew u := decide (u = 7)
  grant f := if f = 5 then .chan 7 9 else .free
  image _ := 0
  joins _ := false
  devs _ := none

/-- I-C5 refuses it. -/
theorem running_brick_gets_no_channel : ¬ Admit small forcesChannel := fun a =>
  (a.othersAbsent 5 9 (by decide)).elim (fun h => absurd h (by decide))
    (fun h => absurd (h 9) (by decide))

/-- I-C5. A place is kept for a name that comes later. Until then the two are not
    connected, and after that they are. -/
theorem place_is_kept :
    Admit small keepsPlace ∧ ¬ Connected (start small keepsPlace) 7 8 ∧
      Admit (start small keepsPlace) takesPlace ∧
      Connected (start (start small keepsPlace) takesPlace) 7 8 := by
  have only : ∀ f, keepsPlace.grant f ≠ .free → f = 5 := by
    intro f hf
    by_cases h5 : f = 5
    · exact h5
    · simp [keepsPlace, h5] at hf
  refine ⟨?_, ?_, ?_, ⟨5, by decide, by decide, Or.inl (by decide)⟩⟩
  · constructor
    · intro u hu f
      have : u = 7 := of_decide_eq_true hu
      subst this
      simp only [small]
      repeat' split
      all_goals simp_all [Owner.holds]
    · intro u hu d
      have : u = 7 := of_decide_eq_true hu
      subst this
      by_cases hd : d = 0 <;> simp [small, hd]
    · intro f hf; have := only f hf; subst this; exact Or.inl (by decide)
    · intro _ _ _; rfl
    · intro f hf ho; have := only f hf; subst this; exact absurd ho (by decide)
    · intro f u hu; by_cases h5 : f = 5 <;> simp [keepsPlace, h5] at hu
    · intro f a b hc
      by_cases h5 : f = 5
      · simp only [keepsPlace, h5, ite_true] at hc
        exact Or.inl (decide_eq_true (Owner.chan.inj hc).1.symm)
      · simp [keepsPlace, h5] at hc
    · intro f u hu
      by_cases h5 : f = 5
      · simp only [keepsPlace, h5, ite_true, Owner.holds, Bool.or_eq_true, decide_eq_true_eq] at hu
        cases hu with
        | inl e => subst e; exact Or.inl rfl
        | inr e =>
          subst e; refine Or.inr (fun g => ?_)
          simp only [small]
          repeat' split
          all_goals simp_all [Owner.holds]
      · simp [keepsPlace, h5, Owner.holds] at hu
    · intro f hf; have := only f hf; subst this; exact ⟨7, by decide⟩
    · intro f a b hc
      by_cases h5 : f = 5
      · simp only [keepsPlace, h5, ite_true] at hc
        have h := Owner.chan.inj hc
        rw [← h.1, ← h.2]; decide
      · simp [keepsPlace, h5] at hc
    · intro f hf; exact Bool.noConfusion hf
    · intro d u h; exact absurd h (by simp [keepsPlace])
  · intro ⟨f, _, h8, _⟩
    simp only [start, keepsPlace, small] at h8
    simp at h8
    repeat' split at h8
    all_goals simp_all [Owner.holds]
  · constructor
    · intro u hu f
      have : u = 8 := of_decide_eq_true hu
      subst this
      simp only [start, keepsPlace, small]
      simp
      repeat' split
      all_goals simp_all [Owner.holds]
    · intro u hu d
      have : u = 8 := of_decide_eq_true hu
      subst this
      by_cases hd : d = 0 <;> simp [start, keepsPlace, small, hd]
    · intro f hf; exact absurd rfl hf
    · intro _ _ _; rfl
    · intro f hf _; exact absurd rfl hf
    · intro f u hu; exact Owner.noConfusion hu
    · intro f a b hc; exact Owner.noConfusion hc
    · intro f u hu; exact Bool.noConfusion hu
    · intro f hf; exact absurd rfl hf
    · intro f a b hc; exact Owner.noConfusion hc
    · intro f hf
      have : f = 5 := of_decide_eq_true hf
      subst this
      exact ⟨8, 7, rfl, by decide, Or.inr (by decide)⟩
    · intro d u h; exact absurd h (by simp [takesPlace])

/-- Brick 1 was started again by a plan that left the channel in frame 3 out. Brick 2
    still runs, so the channel still carries the name of brick 1. -/
def revoked : Machine :=
  { small with maps := fun u f => small.maps u f && !(decide (u = 1) && decide (f = 3)) }

/-- Ending without a plan does not give brick 1 that channel back. -/
theorem restart_does_not_undo_a_plan :
    (stop revoked 1 leavesNone).owner 3 = .chan 1 2 ∧
      (start (refilled revoked 1 leavesNone small.mem) (again revoked 1 small.mem)).maps 1 3 = false :=
  ⟨by decide, by decide⟩

/-- The new brick 1 takes device 0, which brick 9 holds and uses. -/
def thief : Request where
  isNew u := decide (u = 1)
  grant _ := .free
  image _ := 0
  joins _ := false
  devs d := if d = 0 then some 1 else none

/-- I-D6 is needed: without the check on the device the running brick 9 would lose it. -/
theorem device_check_is_needed :
    ¬ Admit (stop small 1 leavesNone) thief ∧ (stop small 1 leavesNone).dev 0 = some 9 ∧
      (start (stop small 1 leavesNone) thief).dev 0 = some 1 :=
  ⟨fun a => absurd (a.devNew 0 1 rfl).2 (by decide), by decide, by decide⟩

/-- A name that is left on a channel does not connect: brick 1 lost frame 3, so what it
    does is foreign to brick 2. -/
theorem revoked_is_not_connected : ¬ Connected revoked 1 2 := by
  intro ⟨f, h1, _, h⟩
  have h3 : f = 3 := by
    cases h with
    | inl h => exact small_chan h
    | inr h => exact small_chan h
  subst h3
  exact absurd h1 (by decide)

end Wall
