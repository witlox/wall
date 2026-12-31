/-
  Proofs of the claims in `Statement.lean`, and small machines that show the claims are
  not empty and that the assumptions are needed.
-/
import BridgeStatement
import Proof

namespace Wall.Bridge

/-! ## Reading a word

As soon as a remainder is involved, Lean's `omega` rests on `Classical.choice`, which we
do not allow. So divisions and remainders are done by hand here, and `omega` does the rest. -/

theorem div_of_eq {w q r n : Nat} (hn : 0 < n) (hw : w = r + n * q) (hr : r < n) : w / n = q := by
  rw [hw, Nat.add_mul_div_left _ _ hn, Nat.div_eq_of_lt hr, Nat.zero_add]

theorem mod_of_eq {w q r n : Nat} (hw : w = r + n * q) (hr : r < n) : w % n = r := by
  rw [hw, Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt hr]

/-- A multiple of the page size, written as one. -/
theorem pages {n k : Nat} (h : n % k = 0) : n = k * (n / k) := by
  have := Nat.div_add_mod n k
  rw [h, Nat.add_zero] at this
  exact this.symm

/-- A word made of a page number `k`, the flags `f` below bit 9, the level bits `m`, and
    flags `j` above the address. -/
theorem decode {w k f m j : Nat} (hk : k < 1099511627776) (hm : m < 8) (hf : f < 512)
    (hw : w = 4096 * k + (4503599627370496 * j + m * 512 + f)) :
    address w = 4096 * k ∧ (present w ↔ f % 2 = 1) ∧ (large w ↔ f / 128 % 2 = 1) := by
  refine ⟨?_, ?_, ?_⟩
  · unfold address
    rw [div_of_eq (q := k + 1099511627776 * j) (r := m * 512 + f) (by decide) (by omega) (by omega),
      Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt hk, Nat.mul_comm]
  · unfold present
    have e : w = f + 2 * (2048 * k + 2251799813685248 * j + m * 256) := by omega
    rw [e, Nat.add_mul_mod_self_left]
  · unfold large
    have e : w = f + 128 * (2 * (16 * k + 17592186044416 * j + m * 2)) := by omega
    rw [e, Nat.add_mul_div_left _ _ (by decide), Nat.add_mul_mod_self_left]

theorem zero_absent : ¬ present 0 := by unfold present; decide

/-- What a present word from `leaf` is: a page inside the range. -/
theorem leaf_page {level g start len base w : Nat}
    (h : TableSpec.SatisfiesLeaf level g start len base w) (hp : present w) :
    base ≤ address w ∧ address w + TableSpec.pageSize level ≤ base + len ∧
      (level = 1 ∨ level = 2) ∧ (level = 2 → large w) := by
  cases h with
  | inr h => rw [h.1] at hp; exact absurd hp zero_absent
  | inl h =>
    obtain ⟨host, p, e⟩ := h
    have h2 := p.inside
    have h3 := p.place
    have h4 := p.reaches
    have hw := p.whole.2
    unfold TableSpec.reach at h4
    cases p.known with
    | inl k =>
      subst k
      have hs : TableSpec.pageSize 1 = 4096 := rfl
      rw [hs] at h2 h4 hw ⊢
      have hh := pages hw
      have hb : TableSpec.leafBits 1 = 4503599627370496 * 1792 + 0 * 512 + 103 := by decide
      have d := decode (w := w) (k := host / 4096) (f := 103) (m := 0) (j := 1792)
        (by omega) (by decide) (by decide) (by rw [e, hb]; omega)
      rw [d.1, ← hh]
      exact ⟨by omega, by omega, .inl rfl, fun c => absurd c (by decide)⟩
    | inr k =>
      subst k
      have hs : TableSpec.pageSize 2 = 2097152 := rfl
      rw [hs] at h2 h4 hw ⊢
      have hh := pages hw
      have hb : TableSpec.leafBits 2 = 4503599627370496 * 1792 + 0 * 512 + 231 := by decide
      have d := decode (w := w) (k := 512 * (host / 2097152)) (f := 231) (m := 0) (j := 1792)
        (by omega) (by decide) (by decide) (by rw [e, hb]; omega)
      rw [d.1]
      exact ⟨by omega, by omega, .inr rfl, fun _ => d.2.2.mpr (by decide)⟩

/-- What a present word from `link` is: a table in the area for the level below. -/
theorem link_table {level next area areaLen w : Nat}
    (h : TableSpec.SatisfiesLink level next area areaLen w) (hp : present w) :
    ¬ large w ∧ address w % 4096 = 0 ∧ area ≤ address w ∧ address w + 4096 ≤ area + areaLen := by
  cases h with
  | inr h => rw [h.1] at hp; exact absurd hp zero_absent
  | inl h =>
    obtain ⟨p, e⟩ := h
    have h4 := p.reaches
    unfold TableSpec.reach at h4
    have hh := pages p.whole
    have key : ∃ m, m < 8 ∧ TableSpec.linkBits level = 4503599627370496 * 1536 + m * 512 + 39 := by
      cases p.known with
      | inl k => subst k; exact ⟨1, by decide, by decide⟩
      | inr k => cases k with
        | inl k => subst k; exact ⟨2, by decide, by decide⟩
        | inr k => subst k; exact ⟨3, by decide, by decide⟩
    obtain ⟨m, hm, hb⟩ := key
    have d := decode (w := w) (k := next / 4096) (f := 39) (m := m) (j := 1536)
      (by omega) hm (by decide) (by rw [e, hb]; omega)
    rw [d.1, ← hh]
    exact ⟨fun c => absurd (d.2.2.mp c) (by decide), p.whole, p.inside⟩

/-! ## A walk stays inside -/

/-- An entry that leads on leads to a table of this brick, one level down. -/
theorem next_table {word : Nat → Nat} {x : Tables} {b : Brick} {own : Range} (hb : Built own word x b)
    {l t g : Nat} (hp : present (entry word (l + 2) t g)) (hl : ¬ large (entry word (l + 2) t g))
    (l4 : l + 2 ≤ 4) (h1 : t % 4096 = 0) (h2 : x.area (l + 2) ≤ t)
    (h3 : t + 4096 ≤ x.area (l + 2) + x.areaLen (l + 2)) :
    address (entry word (l + 2) t g) % 4096 = 0 ∧ x.area (l + 1) ≤ address (entry word (l + 2) t g) ∧
      address (entry word (l + 2) t g) + 4096 ≤ x.area (l + 1) + x.areaLen (l + 1) := by
  cases hb.words (l + 2) t _ (by omega) l4 h1 h2 h3
    (Nat.mod_lt (g / (4096 * 512 ^ (l + 2 - 1))) (by decide)) with
  | inl z => unfold entry at hp; rw [z] at hp; exact absurd hp zero_absent
  | inr c => cases c with
    | inl c =>
      obtain ⟨le, r, _, g', s⟩ := c
      exact absurd ((leaf_page s hp).2.2.2 (by omega)) hl
    | inr c =>
      obtain ⟨_, next, s⟩ := c
      exact (link_table s hp).2

theorem walk_stays {word : Nat → Nat} {x : Tables} {b : Brick} {own : Range}
    (hb : Built own word x b) {level t g h : Nat}
    (hw : Walk word level t g h) : 1 ≤ level → level ≤ 4 → t % 4096 = 0 → x.area level ≤ t →
    t + 4096 ≤ x.area level + x.areaLen level → ∃ r ∈ b.ranges, r.base ≤ h ∧ h < r.base + r.len := by
  induction hw with
  | @small t g hp =>
    intro l1 l4 h1 h2 h3
    cases hb.words 1 t _ l1 l4 h1 h2 h3 (Nat.mod_lt (g / (4096 * 512 ^ (1 - 1))) (by decide)) with
    | inl z => unfold entry at hp; rw [z] at hp; exact absurd hp zero_absent
    | inr c => cases c with
      | inr c => exact absurd c.1 (by decide)
      | inl c =>
        obtain ⟨_, r, hr, g', s⟩ := c
        have q := leaf_page s hp
        have m := Nat.mod_lt g (show 0 < 4096 by decide)
        have hs : TableSpec.pageSize 1 = 4096 := rfl
        rw [hs] at q
        refine ⟨r, hr, Nat.le_trans q.1 (Nat.le_add_right _ _), ?_⟩
        exact Nat.lt_of_lt_of_le (Nat.add_lt_add_left m _) q.2.1
  | @large2 t g hp hl =>
    intro l1 l4 h1 h2 h3
    cases hb.words 2 t _ l1 l4 h1 h2 h3 (Nat.mod_lt (g / (4096 * 512 ^ (2 - 1))) (by decide)) with
    | inl z => unfold entry at hp; rw [z] at hp; exact absurd hp zero_absent
    | inr c => cases c with
      | inr c => obtain ⟨_, next, s⟩ := c; exact absurd hl (link_table s hp).1
      | inl c =>
        obtain ⟨_, r, hr, g', s⟩ := c
        have q := leaf_page s hp
        have m := Nat.mod_lt g (show 0 < 2097152 by decide)
        have hs : TableSpec.pageSize 2 = 2097152 := rfl
        rw [hs] at q
        refine ⟨r, hr, Nat.le_trans q.1 (Nat.le_add_right _ _), ?_⟩
        exact Nat.lt_of_lt_of_le (Nat.add_lt_add_left m _) q.2.1
  | @large3 t g hp hl =>
    intro l1 l4 h1 h2 h3
    cases hb.words 3 t _ l1 l4 h1 h2 h3 (Nat.mod_lt (g / (4096 * 512 ^ (3 - 1))) (by decide)) with
    | inl z => unfold entry at hp; rw [z] at hp; exact absurd hp zero_absent
    | inr c => cases c with
      | inr c => obtain ⟨_, next, s⟩ := c; exact absurd hl (link_table s hp).1
      | inl c => exact absurd c.1 (by decide)
  | @down l t g h hp hl _ ih =>
    intro _ l4 h1 h2 h3
    have q := next_table hb hp hl l4 h1 h2 h3
    exact ih (Nat.succ_le_succ (Nat.zero_le l)) (Nat.le_of_succ_le l4) q.1 q.2.1 q.2.2

/-! ## Words outside the tables do not matter -/

theorem slot_in {t : Tables} {level a i : Nat} (l1 : 1 ≤ level) (l4 : level ≤ 4) (h2 : t.area level ≤ a)
    (h3 : a + 4096 ≤ t.area level + t.areaLen level) (hi : i < 512) : t.has (a + 8 * i) :=
  ⟨level, l1, l4, by omega, by omega⟩

theorem built_word {own : Range} {word word' : Nat → Nat} {t : Tables} {b : Brick}
    (e : ∀ a, t.has a → word' a = word a) (h : Built own word t b) : Built own word' t b where
  mine := h.mine
  root := h.root
  words level a i l1 l4 h1 h2 h3 hi := by
    rw [e _ (slot_in l1 l4 h2 h3 hi)]; exact h.words level a i l1 l4 h1 h2 h3 hi

theorem walk_same {own : Range} {word word' : Nat → Nat} {x : Tables} {b : Brick}
    (e : ∀ a, x.has a → word' a = word a) (hb : Built own word x b) {level t g h : Nat}
    (hw : Walk word level t g h) : 1 ≤ level → level ≤ 4 → t % 4096 = 0 → x.area level ≤ t →
    t + 4096 ≤ x.area level + x.areaLen level → Walk word' level t g h := by
  have same : ∀ {level t g}, 1 ≤ level → level ≤ 4 → x.area level ≤ t →
      t + 4096 ≤ x.area level + x.areaLen level → entry word level t g = entry word' level t g :=
    fun l1 l4 h2 h3 => (e _ (slot_in l1 l4 h2 h3 (Nat.mod_lt _ (by decide)))).symm
  induction hw with
  | small hp =>
    intro l1 l4 _ h2 h3
    rw [same l1 l4 h2 h3] at hp ⊢; exact .small hp
  | large2 hp hl =>
    intro l1 l4 _ h2 h3
    rw [same l1 l4 h2 h3] at hp hl ⊢; exact .large2 hp hl
  | large3 hp hl =>
    intro l1 l4 _ h2 h3
    rw [same l1 l4 h2 h3] at hp hl ⊢; exact .large3 hp hl
  | @down l t g h hp hl _ ih =>
    intro l1 l4 h1 h2 h3
    have q := next_table hb hp hl l4 h1 h2 h3
    have k := ih (Nat.succ_le_succ (Nat.zero_le l)) (Nat.le_of_succ_le l4) q.1 q.2.1 q.2.2
    rw [same l1 l4 h2 h3] at hp hl k
    exact .down hp hl k

/-! ## Ranges and frames -/

theorem range_covers {r : Range} {f : Frame} :
    r.covers f = true ↔ r.base ≤ f * 4096 ∧ f * 4096 + 4096 ≤ r.base + r.len := by
  unfold Range.covers; exact decide_eq_true_iff

theorem range_touches {r : Range} {f : Frame} :
    r.touches f = true ↔ 0 < r.len ∧ r.base < f * 4096 + 4096 ∧ f * 4096 < r.base + r.len := by
  unfold Range.touches; exact decide_eq_true_iff

theorem brick_has {b : Brick} {f : Frame} : b.has f = true ↔ ∃ r ∈ b.ranges, r.covers f = true := by
  unfold Brick.has; exact List.any_eq_true

theorem no_common {a b : Range} {f : Frame}
    (h : RegionSpec.SatisfiesDisjoint a.base a.len b.base b.len true)
    (ha : a.covers f = true) (hb : b.covers f = true) : False :=
  h.1 rfl ⟨f * 4096, ⟨(range_covers.mp ha).1, Nat.lt_of_lt_of_le (Nat.lt_add_of_pos_right (by decide)) (range_covers.mp ha).2⟩,
    ⟨(range_covers.mp hb).1, Nat.lt_of_lt_of_le (Nat.lt_add_of_pos_right (by decide)) (range_covers.mp hb).2⟩⟩

theorem no_touch {a b : Range} {f : Frame}
    (h : RegionSpec.SatisfiesDisjoint a.base a.len b.base b.len true)
    (ha : a.touches f = true) (hb : b.covers f = true) : False := by
  have x := range_touches.mp ha
  have y := range_covers.mp hb
  by_cases c : a.base ≤ f * 4096
  · exact h.1 rfl ⟨f * 4096, ⟨c, x.2.2⟩, ⟨y.1, Nat.lt_of_lt_of_le (Nat.lt_add_of_pos_right (by decide)) y.2⟩⟩
  · exact h.1 rfl ⟨a.base, ⟨Nat.le_refl _, Nat.lt_add_of_pos_right x.1⟩,
      ⟨Nat.le_trans y.1 (Nat.le_of_lt (Nat.lt_of_not_le c)), Nat.lt_of_lt_of_le x.2.1 y.2⟩⟩

/-- An address in a range of whole pages lies in a frame of that range. -/
theorem frame_of {r : Range} {low high h : Nat}
    (hu : PageSpec.SatisfiesUsable r.base r.len r.start low high true)
    (h1 : r.base ≤ h) (h2 : h < r.base + r.len) : r.covers (h / 4096) = true := by
  have u := hu.mp rfl
  have e1 := pages u.whole.1
  have e2 := pages u.whole.2.1
  have e := Nat.div_add_mod h 4096
  have m := Nat.mod_lt h (show 0 < 4096 by decide)
  have key : r.base ≤ h / 4096 * 4096 ∧ h / 4096 * 4096 + 4096 ≤ r.base + r.len := by
    generalize r.base / 4096 = p at e1
    generalize r.len / 4096 = q at e2
    generalize h / 4096 = k at e ⊢
    generalize h % 4096 = z at e m
    clear u hu
    exact ⟨by omega, by omega⟩
  exact range_covers.mpr key

/-! ## What holds all the time -/

structure Good (s : State) : Prop where
  compared : Compared s s.plan
  built : ∀ b ∈ s.plan.bricks, s.up b.name = true → Built s.own s.hw.word (s.tables b.name) b
  known : ∀ u, s.up u = true → ∃ b ∈ s.plan.bricks, b.name = u
  wiped : ∀ f, s.machine.owner f = .free → s.mem f = 0
  placed : ∀ core u, s.hw.on core = some u → s.up u = true ∧ s.hw.root core = (s.tables u).root ∧
    ∃ b ∈ s.plan.bricks, b.name = u ∧ b.hasCore core

theorem compared_same {s : State} {plan : Plan} (h : Compared s plan) {a b : Brick} {f : Frame}
    (ha : a ∈ plan.bricks) (hb : b ∈ plan.bricks) (fa : a.has f = true) (fb : b.has f = true) : a = b := by
  obtain ⟨r, hr, r1⟩ := brick_has.mp fa
  obtain ⟨q, hq, q1⟩ := brick_has.mp fb
  by_cases e : a.name = b.name
  · exact h.names a ha b hb e
  · exact (no_common (h.apart a ha b hb e r hr q hq) r1 q1).elim

/-- Memory of a planned brick is memory for bricks. -/
theorem for_bricks {s : State} {plan : Plan} (h : Compared s plan) {a : Brick} {f : Frame}
    (ha : a ∈ plan.bricks) (fa : a.has f = true) : s.forBricks f = true := by
  obtain ⟨r, hr, r1⟩ := brick_has.mp fa
  obtain ⟨m, hm, u⟩ := h.usable a ha r hr
  have i := (u.mp rfl).inside
  have c := range_covers.mp r1
  have k : s.own.touches f = false := by
    cases e : s.own.touches f with
    | false => rfl
    | true => exact (no_touch (h.ownKept a ha r hr) e r1).elim
  unfold State.forBricks
  rw [k, Bool.not_false, Bool.and_true]
  exact List.any_eq_true.mpr ⟨m, hm, range_covers.mpr ⟨Nat.le_trans i.1 c.1, Nat.le_trans c.2 i.2⟩⟩

theorem holder_some {s : State} {f : Frame} {b : Brick} (h : s.holder f = some b) :
    b ∈ s.plan.bricks ∧ s.up b.name = true ∧ b.has f = true := by
  unfold State.holder at h
  have h1 := List.find?_some h
  rw [Bool.and_eq_true] at h1
  exact ⟨List.mem_of_find?_eq_some h, h1.1, h1.2⟩

theorem holder_of {s : State} (g : Compared s s.plan) {f : Frame} {b : Brick} (hb : b ∈ s.plan.bricks)
    (hu : s.up b.name = true) (hf : b.has f = true) : s.holder f = some b := by
  cases h : s.holder f with
  | some c =>
    have k := holder_some h
    rw [compared_same g k.1 hb k.2.2 hf]
  | none =>
    unfold State.holder at h
    have := List.find?_eq_none.mp h b hb
    rw [hu, hf] at this
    exact absurd rfl this

theorem holder_none {s : State} {f : Frame} (h : s.holder f = none) {b : Brick} (hb : b ∈ s.plan.bricks)
    (hu : s.up b.name = true) : b.has f = false := by
  unfold State.holder at h
  have := List.find?_eq_none.mp h b hb
  cases e : b.has f with
  | false => rfl
  | true => rw [hu, e] at this; exact absurd rfl this

theorem owner_eq (s : State) (f : Frame) : s.machine.owner f =
    if s.forBricks f then (match s.holder f with
      | some b => .brick b.name
      | none => if s.left f then .handover else .free) else .monitor := rfl

theorem owner_brick {s : State} {f : Frame} {b : Brick} (g : Compared s s.plan) (hb : b ∈ s.plan.bricks)
    (hu : s.up b.name = true) (hf : b.has f = true) : s.machine.owner f = .brick b.name := by
  rw [owner_eq, for_bricks g hb hf, holder_of g hb hu hf]; rfl

theorem brick_owner {s : State} {f : Frame} {u : BrickId} (h : s.machine.owner f = .brick u) :
    ∃ b ∈ s.plan.bricks, b.name = u ∧ s.up u = true ∧ b.has f = true ∧ s.holder f = some b := by
  rw [owner_eq] at h
  cases ho : s.forBricks f with
  | false => rw [ho] at h; exact Owner.noConfusion h
  | true =>
    rw [ho] at h
    cases hh : s.holder f with
    | none =>
      rw [hh] at h
      cases hl : s.left f with
      | true => rw [hl] at h; exact Owner.noConfusion h
      | false => rw [hl] at h; exact Owner.noConfusion h
    | some b =>
      rw [hh] at h
      have e : b.name = u := Owner.brick.inj h
      have k := holder_some hh
      exact ⟨b, k.1, e, e ▸ k.2.1, k.2.2, rfl⟩

theorem maps_iff {s : State} {u : BrickId} {f : Frame} : s.machine.maps u f = true ↔
    ∃ b ∈ s.plan.bricks, b.name = u ∧ s.up b.name = true ∧ b.has f = true := by
  change (s.plan.bricks.any _) = true ↔ _
  rw [List.any_eq_true]
  constructor
  · intro ⟨b, hb, h⟩
    rw [Bool.and_eq_true, Bool.and_eq_true] at h
    exact ⟨b, hb, of_decide_eq_true h.1, h.2.1, h.2.2⟩
  · intro ⟨b, hb, h1, h2, h3⟩
    refine ⟨b, hb, ?_⟩
    rw [Bool.and_eq_true, Bool.and_eq_true]
    exact ⟨decide_eq_true h1, h2, h3⟩

theorem maps_owner {s : State} (g : Compared s s.plan) {u : BrickId} {f : Frame} :
    s.machine.maps u f = true ↔ s.machine.owner f = .brick u := by
  rw [maps_iff]
  constructor
  · intro ⟨b, hb, h1, h2, h3⟩; subst h1; exact owner_brick g hb h2 h3
  · intro h; obtain ⟨b, hb, h1, h2, h3, _⟩ := brick_owner h
    exact ⟨b, hb, h1, h1 ▸ h2, h3⟩

theorem never_chan {s : State} {f : Frame} {a b : BrickId} : s.machine.owner f ≠ .chan a b := by
  rw [owner_eq]
  cases s.forBricks f with
  | false => exact fun h => Owner.noConfusion h
  | true =>
    cases s.holder f with
    | some b => exact fun h => Owner.noConfusion h
    | none => cases s.left f with
      | true => exact fun h => Owner.noConfusion h
      | false => exact fun h => Owner.noConfusion h

theorem good_wf {s : State} (g : Good s) : WF s.machine where
  mapped u f h := by
    rw [(maps_owner g.compared).mp h]; exact decide_eq_true rfl
  dma _ _ h := Bool.noConfusion h
  wiped := g.wiped

theorem table_in {s : State} (g : Good s) {core u : Nat} (hu : s.hw.on core = some u) :
    ∃ b ∈ s.plan.bricks, b.name = u ∧ s.up b.name = true ∧
      Built s.own s.hw.word (s.tables b.name) b ∧ s.hw.root core = (s.tables b.name).root := by
  obtain ⟨up, r, b, hb, e, _⟩ := g.placed core u hu
  subst e
  exact ⟨b, hb, rfl, up, g.built b hb up, r⟩

/-- An address that a brick reaches is in one of its ranges. -/
theorem reach_range {s : State} (g : Good s) {core u h : Nat} (hu : s.hw.on core = some u)
    (hw : s.hw.reaches core h) : ∃ b ∈ s.plan.bricks, b.name = u ∧ s.up b.name = true ∧
      ∃ r ∈ b.ranges, r.base ≤ h ∧ h < r.base + r.len := by
  obtain ⟨b, hb, e, up, t, r⟩ := table_in g hu
  obtain ⟨a, hw⟩ := hw
  rw [r] at hw
  exact ⟨b, hb, e, up, walk_stays t hw (by decide) (by decide) t.root.1 t.root.2.1 t.root.2.2⟩

theorem reach_owner {s : State} (g : Good s) {u : BrickId} {f : Frame} (h : s.reaches u f) :
    s.machine.owner f = .brick u := by
  obtain ⟨core, a, hu, hw, hf⟩ := h
  obtain ⟨b, hb, e, up, r, hr, h1, h2⟩ := reach_range g hu hw
  subst e
  obtain ⟨_, _, usable⟩ := g.compared.usable b hb r hr
  exact owner_brick g.compared hb up (brick_has.mpr ⟨r, hr, hf ▸ frame_of usable h1 h2⟩)

theorem machine_ext {m n : Machine} (h1 : ∀ f, m.mem f = n.mem f) (h2 : ∀ f, m.owner f = n.owner f)
    (h3 : ∀ u f, m.maps u f = n.maps u f) (h4 : ∀ d, m.dev d = n.dev d)
    (h5 : ∀ d f, m.dma d f = n.dma d f) : m = n := by
  cases m; cases n
  congr
  · exact funext h1
  · exact funext h2
  · exact funext fun u => funext (h3 u)
  · exact funext h4
  · exact funext fun d => funext (h5 d)

theorem bool_eq {a b : Bool} (h : a = true ↔ b = true) : a = b := by
  cases a <;> cases b
  · rfl
  · exact (h.mpr rfl)
  · exact (h.mp rfl).symm
  · rfl

/-! ## A brick ends -/

theorem end_up {s : State} {u w : BrickId} {left : Frame → Bool} :
    (s.afterEnd u left).up w = true ↔ w ≠ u ∧ s.up w = true := by
  change (if w = u then false else s.up w) = true ↔ _
  by_cases e : w = u
  · rw [ite_eq_left e]; exact ⟨fun h => Bool.noConfusion h, fun h => absurd e h.1⟩
  · rw [ite_eq_right e]; exact ⟨fun h => ⟨e, h⟩, fun h => h.2⟩

theorem end_owner {s : State} (g : Compared s s.plan) (u : BrickId) (left : Frame → Bool) (f : Frame) :
    (s.afterEnd u left).machine.owner f = ownerAfterStop s.machine u left f := by
  have g' : Compared (s.afterEnd u left) (s.afterEnd u left).plan :=
    ⟨g.names, g.usable, g.ownKept, g.apart, g.coresExist, g.coresApart⟩
  unfold ownerAfterStop
  cases ho : s.machine.owner f with
  | chan a b => exact absurd ho never_chan
  | brick w =>
    obtain ⟨b, hb, e, hu, hf, _⟩ := brick_owner ho
    subst e
    dsimp only
    by_cases hw : b.name = u
    · rw [ite_eq_left hw, owner_eq]
      have h1 : (s.afterEnd u left).forBricks f = true := for_bricks g hb hf
      have h2 : (s.afterEnd u left).holder f = none := by
        cases hh : (s.afterEnd u left).holder f with
        | none => rfl
        | some c =>
          have k := holder_some hh
          have : c = b := compared_same g k.1 hb k.2.2 hf
          subst this
          exact absurd hw (end_up.mp k.2.1).1
      have h3 : (s.afterEnd u left).left f = left f := by
        change (if s.machine.owner f = .brick u then left f else s.left f) = _
        rw [ho, hw, ite_eq_left rfl]
      rw [h1, h2, h3]; rfl
    · rw [ite_eq_right hw]
      exact owner_brick (s := s.afterEnd u left) g' hb (end_up.mpr ⟨hw, hu⟩) hf
  | _ =>
    have nb : ∀ v, s.machine.owner f ≠ .brick v := by intro v h; rw [ho] at h; exact Owner.noConfusion h
    have h3 : (s.afterEnd u left).left f = s.left f := by
      change (if s.machine.owner f = .brick u then left f else s.left f) = _
      rw [ite_eq_right (nb u)]
    have h2 : s.forBricks f = true → s.holder f = none ∧ (s.afterEnd u left).holder f = none := by
      intro hown
      refine ⟨?_, ?_⟩
      · cases hh : s.holder f with
        | none => rfl
        | some c => have k := holder_some hh; exact absurd (owner_brick g k.1 k.2.1 k.2.2) (nb _)
      · cases hh : (s.afterEnd u left).holder f with
        | none => rfl
        | some c =>
          have k := holder_some hh
          exact absurd (owner_brick g k.1 (end_up.mp k.2.1).2 k.2.2) (nb _)
    refine Eq.trans ?_ ho
    rw [owner_eq, owner_eq, h3]
    cases hown : s.forBricks f with
    | false =>
      have h1 : (s.afterEnd u left).forBricks f = false := hown
      rw [h1]; rfl
    | true =>
      have h1 : (s.afterEnd u left).forBricks f = true := hown
      rw [h1, (h2 hown).1, (h2 hown).2]

theorem end_step {s : State} (g : Good s) (u : BrickId) (left : Frame → Bool) :
    (s.afterEnd u left).machine = stop s.machine u left := by
  refine machine_ext (fun f => ?_) (end_owner g.compared u left) (fun w f => ?_) (fun _ => rfl) (fun _ _ => rfl)
  · change (if (s.machine.owner f = .brick u ∧ left f = false) ∨ s.machine.owner f = .free then 0 else s.mem f)
      = if ownerAfterStop s.machine u left f = .free then 0 else s.mem f
    have key : ((s.machine.owner f = .brick u ∧ left f = false) ∨ s.machine.owner f = .free) ↔
        ownerAfterStop s.machine u left f = .free := by
      unfold ownerAfterStop
      cases ho : s.machine.owner f with
      | chan a b => exact absurd ho never_chan
      | free => exact ⟨fun _ => rfl, fun _ => .inr rfl⟩
      | monitor => exact ⟨fun h => h.elim (fun h => Owner.noConfusion h.1) (fun h => Owner.noConfusion h),
          fun h => Owner.noConfusion h⟩
      | handover => exact ⟨fun h => h.elim (fun h => Owner.noConfusion h.1) (fun h => Owner.noConfusion h),
          fun h => Owner.noConfusion h⟩
      | brick w =>
        dsimp only
        by_cases hw : w = u
        · subst hw
          rw [ite_eq_left rfl]
          cases left f with
          | true => exact ⟨fun h => h.elim (fun h => Bool.noConfusion h.2) (fun h => Owner.noConfusion h),
              fun h => Owner.noConfusion h⟩
          | false => exact ⟨fun _ => rfl, fun _ => .inl ⟨rfl, rfl⟩⟩
        · rw [ite_eq_right hw]
          exact ⟨fun h => h.elim (fun h => absurd (Owner.brick.inj h.1) hw) (fun h => Owner.noConfusion h),
            fun h => Owner.noConfusion h⟩
    by_cases hc : ownerAfterStop s.machine u left f = .free
    · rw [ite_eq_left hc, ite_eq_left (key.mpr hc)]
    · rw [ite_eq_right hc, ite_eq_right (fun h => hc (key.mp h))]
  · change _ = if w = u then false else s.machine.maps w f
    apply bool_eq
    rw [maps_iff]
    by_cases hw : w = u
    · rw [ite_eq_left hw]
      exact ⟨fun ⟨b, _, h1, h2, _⟩ => absurd (h1.trans hw) (end_up.mp h2).1, fun h => Bool.noConfusion h⟩
    · rw [ite_eq_right hw, maps_iff]
      constructor
      · intro ⟨b, hb, h1, h2, h3⟩; exact ⟨b, hb, h1, (end_up.mp h2).2, h3⟩
      · intro ⟨b, hb, h1, h2, h3⟩; exact ⟨b, hb, h1, end_up.mpr ⟨h1 ▸ hw, h2⟩, h3⟩

/-! ## The monitor puts a program somewhere -/

theorem put_step {s : State} {into : Frame → Bool} {what : Frame → Nat}
    (h : ∀ f, into f = true → s.machine.owner f = .free ∨ s.machine.owner f = .handover) :
    (s.afterPut into what).machine = place s.machine into what := by
  refine machine_ext (fun _ => rfl) (fun f => ?_) (fun _ _ => rfl) (fun _ => rfl) (fun _ _ => rfl)
  change _ = if into f = true then Owner.handover else s.machine.owner f
  have e : (s.afterPut into what).machine.owner f = if s.forBricks f then
      (match s.holder f with
      | some b => .brick b.name
      | none => if (into f || s.left f) then .handover else .free) else .monitor := rfl
  rw [e]
  cases hi : into f with
  | false => rw [ite_eq_right Bool.false_ne_true, owner_eq, Bool.false_or]
  | true =>
    rw [ite_eq_left rfl]
    have ho := h f hi
    rw [owner_eq] at ho
    cases h1 : s.forBricks f with
    | false => rw [h1] at ho; exact ho.elim (fun h => Owner.noConfusion h) (fun h => Owner.noConfusion h)
    | true =>
      cases h2 : s.holder f with
      | some b => rw [h1, h2] at ho; exact ho.elim (fun h => Owner.noConfusion h) (fun h => Owner.noConfusion h)
      | none => rfl

/-! ## A new plan starts -/

/-- The new brick that gets this frame. -/
def newHolder (plan : Plan) (starts : BrickId → Bool) (f : Frame) : Option Brick :=
  plan.bricks.find? fun b => starts b.name && b.has f

/-- The start of the model that a new plan stands for. -/
def request (plan : Plan) (starts : BrickId → Bool) : Request where
  isNew := starts
  grant f := match newHolder plan starts f with | some b => .brick b.name | none => .free
  image f := match newHolder plan starts f with | some b => b.image f | none => 0
  joins _ := false
  devs _ := none

theorem new_some {plan : Plan} {starts : BrickId → Bool} {f : Frame} {b : Brick}
    (h : newHolder plan starts f = some b) : b ∈ plan.bricks ∧ starts b.name = true ∧ b.has f = true := by
  unfold newHolder at h
  have h1 := List.find?_some h
  rw [Bool.and_eq_true] at h1
  exact ⟨List.mem_of_find?_eq_some h, h1.1, h1.2⟩

theorem new_none {plan : Plan} {starts : BrickId → Bool} {f : Frame}
    (h : newHolder plan starts f = none) {b : Brick} (hb : b ∈ plan.bricks) (hs : starts b.name = true) :
    b.has f = false := by
  unfold newHolder at h
  have := List.find?_eq_none.mp h b hb
  cases e : b.has f with
  | false => rfl
  | true => rw [hs, e] at this; exact absurd rfl this

theorem new_any {plan : Plan} {starts : BrickId → Bool} {f : Frame} :
    (plan.bricks.any fun b => starts b.name && b.has f) = true ↔ newHolder plan starts f ≠ none := by
  constructor
  · intro h e
    obtain ⟨b, hb, h1⟩ := List.any_eq_true.mp h
    rw [Bool.and_eq_true] at h1
    rw [new_none e hb h1.1] at h1
    exact Bool.noConfusion h1.2
  · intro h
    cases e : newHolder plan starts f with
    | none => exact absurd e h
    | some b =>
      have k := new_some e
      exact List.any_eq_true.mpr ⟨b, k.1, by rw [k.2.1, k.2.2]; rfl⟩

/-- What the functions said about the bricks at a start. -/
structure Decided (s : State) (plan : Plan) (starts : BrickId → Bool) : Prop where
  ends : EndsAsked s plan fun _ => false
  starts : StartsAsked s plan starts

/-- A brick that still runs is the same brick in the old and in the new plan. -/
theorem stays_named {s : State} {plan : Plan} {starts : BrickId → Bool} (d : Decided s plan starts)
    {u : BrickId} (h : s.up u = true) : s.keeps plan u := by
  obtain ⟨named, same, k⟩ := d.ends
  obtain ⟨_, hsame, he⟩ := k u
  apply hsame.mp
  cases e : same u with
  | true => rfl
  | false => exact Bool.noConfusion (he.mpr ⟨h, fun x => by rw [e] at x; exact Bool.noConfusion x.2⟩)

/-- A brick that starts does not run yet. -/
theorem starts_down {s : State} {plan : Plan} {starts : BrickId → Bool} (d : Decided s plan starts)
    {u : BrickId} (h : starts u = true) : s.up u = false := by
  obtain ⟨named, same, k⟩ := d.starts
  obtain ⟨_, hsame, hs⟩ := k u
  cases e : s.up u with
  | false => rfl
  | true =>
    cases (hs.mp h).2 with
    | inl c => rw [hsame.mpr (stays_named d e)] at c; exact Bool.noConfusion c
    | inr c => exact e.symm.trans c.2

theorem starts_named {s : State} {plan : Plan} {starts : BrickId → Bool} (d : Decided s plan starts)
    {u : BrickId} (h : starts u = true) : ∃ b ∈ plan.bricks, b.name = u := by
  obtain ⟨named, same, k⟩ := d.starts
  obtain ⟨hn, _, hs⟩ := k u
  exact hn.mp (hs.mp h).1

/-- A running brick, seen from the new plan: the same brick is in it. -/
theorem keeps {s : State} (g : Compared s s.plan) {plan : Plan} {starts : BrickId → Bool}
    (d : Decided s plan starts) {b : Brick} (hb : b ∈ s.plan.bricks) (hu : s.up b.name = true) : b ∈ plan.bricks := by
  obtain ⟨c, hc, hc', e⟩ := stays_named d hu
  rw [← g.names c hc' b hb e]; exact hc

theorem kept_was {s : State} {plan : Plan} (c : Compared s plan) {starts : BrickId → Bool}
    (d : Decided s plan starts) {b : Brick} (hb : b ∈ plan.bricks) (hu : s.up b.name = true) : b ∈ s.plan.bricks := by
  obtain ⟨a, ha, ha', e⟩ := stays_named d hu
  rw [← c.names a ha b hb e]; exact ha'

section
variable {s : State} (g : Good s) {plan : Plan} {starts : BrickId → Bool}
  (c : Compared s plan) (d : Decided s plan starts)
include g c d

/-- Memory that a new brick gets belongs to nobody. -/
theorem new_is_unheld {f : Frame} {b : Brick} (h : newHolder plan starts f = some b) :
    s.machine.owner f = .free ∨ s.machine.owner f = .handover := by
  have k := new_some h
  rw [owner_eq, for_bricks c k.1 k.2.2]
  cases hh : s.holder f with
  | some a =>
    have q := holder_some hh
    have : a = b := compared_same c (keeps g.compared d q.1 q.2.1) k.1 q.2.2 k.2.2
    subst this
    rw [starts_down d k.2.1] at q
    exact Bool.noConfusion q.2.1
  | none =>
    cases s.left f with
    | true => exact .inr rfl
    | false => exact .inl rfl

omit g d in
/-- What the request says about memory of a new brick. -/
theorem asks {f : Frame} {b : Brick} (hb : b ∈ plan.bricks) (hs : starts b.name = true)
    (hf : b.has f = true) : (request plan starts).grant f = .brick b.name ∧
      (request plan starts).image f = b.image f := by
  have e : newHolder plan starts f = some b := by
    cases e : newHolder plan starts f with
    | none => rw [new_none e hb hs] at hf; exact Bool.noConfusion hf
    | some a =>
      have k := new_some e
      rw [compared_same c k.1 hb k.2.2 hf]
  constructor
  · change (match newHolder plan starts f with | some b => Owner.brick b.name | none => .free) = _
    rw [e]
  · change (match newHolder plan starts f with | some b => b.image f | none => 0) = _
    rw [e]

theorem admitted (w : ∀ b ∈ plan.bricks, starts b.name = true → ∀ f, b.has f = true → s.mem f = b.image f) :
    Admit s.machine (request plan starts) := by
  have some_of : ∀ {f}, (request plan starts).grant f ≠ .free → ∃ b, newHolder plan starts f = some b := by
    intro f h
    cases e : newHolder plan starts f with
    | some b => exact ⟨b, rfl⟩
    | none =>
      have : (request plan starts).grant f = .free := by
        change (match newHolder plan starts f with | some b => Owner.brick b.name | none => .free) = _
        rw [e]
      exact absurd this h
  have grant_eq : ∀ {f b}, newHolder plan starts f = some b →
      (request plan starts).grant f = .brick b.name ∧ (request plan starts).image f = b.image f := by
    intro f b e
    constructor
    · change (match newHolder plan starts f with | some b => Owner.brick b.name | none => .free) = _
      rw [e]
    · change (match newHolder plan starts f with | some b => b.image f | none => 0) = _
      rw [e]
  have nochan : ∀ {f a b}, (request plan starts).grant f ≠ .chan a b := by
    intro f a b h
    obtain ⟨x, e⟩ := some_of (f := f) (by rw [h]; exact fun h => Owner.noConfusion h)
    rw [(grant_eq e).1] at h; exact Owner.noConfusion h
  have isnew : ∀ {f u}, (request plan starts).grant f = .brick u → starts u = true := by
    intro f u h
    obtain ⟨x, e⟩ := some_of (f := f) (by rw [h]; exact fun h => Owner.noConfusion h)
    rw [(grant_eq e).1] at h
    exact Owner.brick.inj h ▸ (new_some e).2.1
  exact {
    stopped := fun u hu f => by
      cases e : s.machine.maps u f with
      | false => rfl
      | true =>
        obtain ⟨b, _, h1, h2, _⟩ := maps_iff.mp e
        rw [h1, starts_down d hu] at h2; exact Bool.noConfusion h2
    idle := fun _ _ _ h => nomatch h
    onlyUnheld := fun f h => by obtain ⟨b, e⟩ := some_of h; exact new_is_unheld g c d e
    blank := fun f h ho => by
      obtain ⟨b, e⟩ := some_of h
      have k := new_some e
      rw [(grant_eq e).2, ← w b k.1 k.2.1 f k.2.2]; exact g.wiped f ho
    checked := fun f h _ => by
      obtain ⟨b, e⟩ := some_of h
      have k := new_some e
      rw [(grant_eq e).2]; exact w b k.1 k.2.1 f k.2.2
    onlyNew := fun _ _ h => isnew h
    oneEndNew := fun _ _ _ h => absurd h nochan
    othersAbsent := fun f u h => by
      obtain ⟨b, e⟩ := some_of (f := f) (holds_ne_free h)
      rw [(grant_eq e).1] at h
      have : b.name = u := of_decide_eq_true h
      exact .inl (this ▸ (new_some e).2.1)
    toBrick := fun f h => by
      obtain ⟨b, e⟩ := some_of h
      exact ⟨b.name, by rw [(grant_eq e).1]; exact decide_eq_true rfl⟩
    twoEnds := fun _ _ _ h => absurd h nochan
    joinsOwn := fun _ h => Bool.noConfusion h
    devNew := fun _ _ h => nomatch h }

omit g c d in
theorem start_up {tables : BrickId → Tables} {on : Nat → Option BrickId}
    {root : Nat → Nat} {u : BrickId} :
    (s.afterStart plan starts tables on root).up u = true ↔ s.up u = true ∨ starts u = true := by
  change (s.up u || starts u) = true ↔ _
  exact Bool.or_eq_true _ _ ▸ Iff.rfl

theorem start_owner {tables : BrickId → Tables} {on : Nat → Option BrickId}
    {root : Nat → Nat} (f : Frame) :
    (s.afterStart plan starts tables on root).machine.owner f = (start s.machine (request plan starts)).owner f := by
  have c' : Compared (s.afterStart plan starts tables on root) (s.afterStart plan starts tables on root).plan :=
    ⟨c.names, c.usable, c.ownKept, c.apart, c.coresExist, c.coresApart⟩
  change _ = if (match newHolder plan starts f with | some b => Owner.brick b.name | none => .free) = .free
    then (if s.machine.owner f = .handover then .free else s.machine.owner f)
    else (match newHolder plan starts f with | some b => Owner.brick b.name | none => .free)
  cases e : newHolder plan starts f with
  | some b =>
    have k := new_some e
    dsimp only
    rw [ite_eq_right (fun h => Owner.noConfusion h)]
    exact owner_brick c' k.1 (start_up.mpr (.inr k.2.1)) k.2.2
  | none =>
    dsimp only
    rw [ite_eq_left rfl]
    cases ho : s.machine.owner f with
    | chan a b => exact absurd ho never_chan
    | brick u =>
      obtain ⟨b, hb, e1, hu, hf, _⟩ := brick_owner ho
      subst e1
      rw [ite_eq_right (fun h => Owner.noConfusion h)]
      exact owner_brick c' (keeps g.compared d hb hu) (start_up.mpr (.inl hu)) hf
    | _ =>
      have nb : ∀ v, s.machine.owner f ≠ .brick v := by
        intro v h; rw [ho] at h; exact Owner.noConfusion h
      have h2 : (s.afterStart plan starts tables on root).holder f = none := by
        cases hh : (s.afterStart plan starts tables on root).holder f with
        | none => rfl
        | some a =>
          have k := holder_some hh
          cases start_up.mp k.2.1 with
          | inl hu => exact absurd (owner_brick g.compared (kept_was c d k.1 hu) hu k.2.2) (nb _)
          | inr hs => rw [new_none e k.1 hs] at k; exact Bool.noConfusion k.2.2
      have h3 : s.forBricks f = (s.afterStart plan starts tables on root).forBricks f := rfl
      have h4 : (s.afterStart plan starts tables on root).left f = false := rfl
      have ho' := ho
      rw [owner_eq] at ho'
      rw [owner_eq, h2, h4, ← h3]
      cases ow : s.forBricks f with
      | false => rw [ow] at ho'; first | exact Owner.noConfusion ho' | rfl
      | true =>
        rw [ow] at ho'
        first
        | rfl
        | (cases hh : s.holder f with
           | some a => rw [hh] at ho'; exact Owner.noConfusion ho'
           | none => cases hl : s.left f with
             | true => rw [hh, hl] at ho'; exact Owner.noConfusion ho'
             | false => rw [hh, hl] at ho'; exact Owner.noConfusion ho')

theorem start_step {tables : BrickId → Tables} {on : Nat → Option BrickId}
    {root : Nat → Nat} :
    (s.afterStart plan starts tables on root).machine = start s.machine (request plan starts) := by
  refine machine_ext (fun f => ?_) (start_owner g c d) (fun u f => ?_) (fun _ => rfl) (fun _ _ => rfl)
  · change (if s.machine.owner f = .handover ∧
      ¬ (plan.bricks.any fun b => starts b.name && b.has f) = true then 0 else s.mem f) =
      if (match newHolder plan starts f with | some b => Owner.brick b.name | none => .free) = .free ∧
        s.machine.owner f = .handover then 0 else s.mem f
    cases e : newHolder plan starts f with
    | some b =>
      dsimp only
      rw [ite_eq_right (fun h => h.2 (new_any.mpr (by rw [e]; exact fun h => nomatch h))),
        ite_eq_right (fun h => Owner.noConfusion h.1)]
    | none =>
      dsimp only
      have n : ¬ (plan.bricks.any fun b => starts b.name && b.has f) = true := fun h => new_any.mp h e
      by_cases ho : s.machine.owner f = .handover
      · rw [ite_eq_left ⟨ho, n⟩, ite_eq_left ⟨rfl, ho⟩]
      · rw [ite_eq_right (fun h => ho h.1), ite_eq_right (fun h => ho h.2)]
  · have c' : Compared (s.afterStart plan starts tables on root) (s.afterStart plan starts tables on root).plan :=
    ⟨c.names, c.usable, c.ownKept, c.apart, c.coresExist, c.coresApart⟩
    change _ = if starts u = true then
      ((match newHolder plan starts f with | some b => Owner.brick b.name | none => .free).holds u ||
        (false && (s.machine.owner f).holds u)) else s.machine.maps u f
    apply bool_eq
    rw [maps_iff]
    by_cases hs : starts u = true
    · rw [ite_eq_left hs, Bool.false_and, Bool.or_false]
      constructor
      · intro ⟨b, hb, h1, _, h3⟩
        cases e : newHolder plan starts f with
        | none => rw [new_none e hb (h1 ▸ hs)] at h3; exact Bool.noConfusion h3
        | some a =>
          have k := new_some e
          rw [compared_same c k.1 hb k.2.2 h3]
          exact decide_eq_true h1
      · intro h
        cases e : newHolder plan starts f with
        | none => rw [e] at h; exact Bool.noConfusion h
        | some a =>
          rw [e] at h
          have k := new_some e
          exact ⟨a, k.1, of_decide_eq_true h, start_up.mpr (.inr k.2.1), k.2.2⟩
    · rw [ite_eq_right hs, maps_iff]
      constructor
      · intro ⟨b, hb, h1, h2, h3⟩
        cases start_up.mp h2 with
        | inl hu => exact ⟨b, kept_was c d hb hu, h1, hu, h3⟩
        | inr h => exact absurd (h1 ▸ h) hs
      · intro ⟨b, hb, h1, h2, h3⟩
        exact ⟨b, keeps g.compared d hb h2, h1, start_up.mpr (.inl h2), h3⟩

end

/-! ## Everything that happens is a step, and `Good` stays -/

theorem step_of {s s' : State} {e : Event} (g : Good s) (h : Happens s e s') :
    (∃ a, Stands e a ∧ Step s.machine a s'.machine) ∨
    (Unseen e ∧ s'.machine = s.machine) := by
  cases h with
  | @write u f x hr =>
    exact .inl ⟨.cpu u f x, rfl, .cpu ((maps_owner g.compared).mpr (reach_owner g hr))⟩
  | trapped _ => exact .inr ⟨trivial, rfl⟩
  | accepted _ _ => exact .inr ⟨trivial, rfl⟩
  | halted _ _ => exact .inr ⟨trivial, rfl⟩
  | wrote _ => exact .inr ⟨trivial, rfl⟩
  | @ended u left _ _ => exact .inl ⟨.stop u left, rfl, end_step g u left ▸ .stop⟩
  | @put into what h => exact .inl ⟨.place into what, rfl, put_step h ▸ .place h⟩
  | @started plan starts tables on root c d1 d2 p =>
    have d : Decided s plan starts := ⟨d1, d2⟩
    exact .inl ⟨.start (request plan starts), ⟨_, rfl, rfl, fun b hb hs f hf => asks c hb hs hf⟩,
      start_step g c d ▸ .start (admitted g c d p.programs)⟩

theorem wf_next {s s' : State} {e : Event} (g : Good s) (h : Happens s e s') : WF s'.machine := by
  cases step_of g h with
  | inl k => obtain ⟨a, _, st⟩ := k; exact rules_kept _ _ _ (good_wf g) st
  | inr k => rw [k.2]; exact good_wf g

theorem new_tables {s : State} {plan : Plan} {starts : BrickId → Bool} {tables : BrickId → Tables}
    {on : Nat → Option BrickId} {root : Nat → Nat} {u : BrickId} : (s.afterStart plan starts tables on root).tables u =
      if starts u = true then tables u else s.tables u := rfl

theorem not_new {s : State} {plan : Plan} {starts : BrickId → Bool} (d : Decided s plan starts)
    {u : BrickId} (h : s.up u = true) : ¬ starts u = true := by
  intro k; rw [starts_down d k] at h; exact Bool.noConfusion h

theorem good_next {s s' : State} {e : Event} (g : Good s) (h : Happens s e s') : Good s' := by
  have wf := wf_next g h
  have c0 := g.compared
  cases h with
  | write _ =>
    exact ⟨⟨c0.names, c0.usable, c0.ownKept, c0.apart, c0.coresExist, c0.coresApart⟩,
      g.built, g.known, wf.wiped, g.placed⟩
  | trapped _ =>
    exact ⟨⟨c0.names, c0.usable, c0.ownKept, c0.apart, c0.coresExist, c0.coresApart⟩,
      g.built, g.known, wf.wiped, g.placed⟩
  | accepted _ _ =>
    exact ⟨⟨c0.names, c0.usable, c0.ownKept, c0.apart, c0.coresExist, c0.coresApart⟩,
      g.built, g.known, wf.wiped, g.placed⟩
  | wrote kept =>
    exact ⟨⟨c0.names, c0.usable, c0.ownKept, c0.apart, c0.coresExist, c0.coresApart⟩,
      fun b hb hu => built_word (kept _ hu) (g.built b hb hu), g.known, wf.wiped, g.placed⟩
  | @halted core _ _ _ =>
    refine ⟨⟨c0.names, c0.usable, c0.ownKept, c0.apart, c0.coresExist, c0.coresApart⟩,
      g.built, g.known, wf.wiped, fun c u hu => ?_⟩
    change (if c = core then none else s.hw.on c) = some u at hu
    by_cases e : c = core
    · rw [ite_eq_left e] at hu; exact nomatch hu
    · rw [ite_eq_right e] at hu; exact g.placed c u hu
  | @ended u left _ idle =>
    refine ⟨⟨c0.names, c0.usable, c0.ownKept, c0.apart, c0.coresExist, c0.coresApart⟩,
      fun b hb hu => g.built b hb (end_up.mp hu).2, fun u hu => g.known u (end_up.mp hu).2, wf.wiped,
      fun c w hw => ?_⟩
    obtain ⟨up, k⟩ := g.placed c w hw
    exact ⟨end_up.mpr ⟨fun e => idle c (e ▸ hw), up⟩, k⟩
  | put _ =>
    exact ⟨⟨c0.names, c0.usable, c0.ownKept, c0.apart, c0.coresExist, c0.coresApart⟩,
      g.built, g.known, wf.wiped, g.placed⟩
  | @started plan starts tables on root c d1 d2 p =>
    have d : Decided s plan starts := ⟨d1, d2⟩
    refine ⟨⟨c.names, c.usable, c.ownKept, c.apart, c.coresExist, c.coresApart⟩,
      fun b hb hu => ?_, fun u hu => ?_, wf.wiped, fun core u hu => ?_⟩
    · rw [new_tables]
      by_cases hs : starts b.name = true
      · rw [ite_eq_left hs]; exact p.built b hb hs
      · rw [ite_eq_right hs]
        have hu' := (start_up.mp hu).elim id (fun h => absurd h hs)
        exact g.built b (kept_was c d hb hu') hu'
    · cases start_up.mp hu with
      | inl h => obtain ⟨b, hb, _, e⟩ := stays_named d h; exact ⟨b, hb, e⟩
      | inr h => exact starts_named d h
    · cases p.placed core with
      | inl k =>
        obtain ⟨up, r, b, hb, e, hc⟩ := g.placed core u (k.1 ▸ hu)
        refine ⟨start_up.mpr (.inl up), ?_, b, keeps g.compared d hb (e ▸ up), e, hc⟩
        rw [new_tables, ite_eq_right (not_new d up)]
        exact k.2.trans r
      | inr k =>
        obtain ⟨b, hb, hs, hc, o, r⟩ := k
        have e : b.name = u := Option.some.inj (o.symm.trans hu)
        subst e
        refine ⟨start_up.mpr (.inr hs), ?_, b, hb, rfl, hc⟩
        rw [new_tables, ite_eq_left hs]
        exact r

theorem good_boot {s : State} (b : Booted s) : Good s := by
  have p := b.nothing.1
  have no : ∀ {x : Brick} {P : Prop}, x ∈ s.plan.bricks → P := by
    intro x P h; rw [p] at h; exact (List.not_mem_nil h).elim
  refine ⟨⟨fun _ h => no h, fun _ h => no h, fun _ h => no h, fun _ h => no h, fun _ h => no h,
    fun _ h => no h⟩, fun _ h => no h, fun u hu => ?_, fun f h => ?_, fun c u hu => ?_⟩
  · rw [(b.nothing.2 u).1] at hu; exact Bool.noConfusion hu
  · rw [owner_eq] at h
    cases e : s.forBricks f with
    | false => rw [e] at h; exact Owner.noConfusion h
    | true =>
      cases hh : s.holder f with
      | some a => rw [e, hh] at h; exact Owner.noConfusion h
      | none => cases hl : s.left f with
        | true => rw [e, hh, hl] at h; exact Owner.noConfusion h
        | false => exact b.wiped f e hl
  · rw [b.cores c] at hu; exact nomatch hu

theorem good {s : State} (r : Reachable s) : Good s := by
  induction r with
  | boot b => exact good_boot b
  | next _ h ih => exact good_next ih h

/-! ## The claims -/

theorem follows_the_model : FollowsTheModel := fun _ r =>
  ⟨good_wf (good r), fun _ _ h => step_of (good r) h⟩

theorem reach_is_own : ReachIsOwn := fun _ r _ _ h =>
  ⟨reach_owner (good r) h, fun _ hv k =>
    hv (Owner.brick.inj ((reach_owner (good r) k).symm.trans (reach_owner (good r) h)))⟩

theorem tables_out_of_reach : TablesOutOfReach := by
  intro s r core u h hu hw v hv ⟨level, l1, l4, k⟩
  have g := good r
  obtain ⟨b, hb, _, _, q, hq, k1⟩ := reach_range g hu hw
  obtain ⟨c, hc, e⟩ := g.known v hv
  subst e
  have m := (g.built c hc hv).mine level l1 l4
  exact (g.compared.ownKept b hb q hq).1 rfl
    ⟨h, ⟨Nat.le_trans m.1 k.1, Nat.lt_of_lt_of_le k.2 m.2⟩, k1⟩

theorem reach_is_usable : ReachIsUsable := by
  intro s r core u h hu hw
  obtain ⟨b, hb, _, _, q, hq, k⟩ := reach_range (good r) hu hw
  obtain ⟨m, hm, x⟩ := (good r).compared.usable b hb q hq
  have i := (x.mp rfl).inside
  exact ⟨m, hm, Nat.le_trans i.1 k.1, Nat.lt_of_lt_of_le k.2 i.2⟩

theorem core_of_one {s : State} {plan : Plan} (c : Compared s plan) {a b : Brick} {core : Nat}
    (ha : a ∈ plan.bricks) (hb : b ∈ plan.bricks) (ca : a.hasCore core) (cb : b.hasCore core) :
    a.name = b.name := by
  by_cases e : a.name = b.name
  · exact e
  · exact ((c.coresApart a ha b hb e).1 rfl ⟨core, ca, cb⟩).elim

theorem cores_apart : CoresApart := by
  intro s r core u hu
  have g := good r
  obtain ⟨_, _, b, hb, e, hc⟩ := g.placed core u hu
  have f := (g.compared.coresExist b hb).mp rfl
  exact ⟨Nat.lt_of_lt_of_le hc.2 f.2, b, hb, e, hc,
    fun c hc' ne k => ne ((core_of_one g.compared hc' hb k hc).trans e)⟩

theorem new_brick_is_as_planned : NewBrickIsAsPlanned := by
  intro s r plan starts s' h b hb hs f hf
  have g' := good (.next r h)
  have o := reach_owner g' hf
  cases h with
  | @started _ _ tables on root c _ _ p =>
    obtain ⟨a, ha, e, _, hh, _⟩ := brick_owner o
    have : a = b := c.names a ha b hb e
    subst this
    have any : (plan.bricks.any fun b => starts b.name && b.has f) = true :=
      List.any_eq_true.mpr ⟨a, hb, by rw [hs, hh]; rfl⟩
    change (if s.machine.owner f = .handover ∧
      ¬ (plan.bricks.any fun b => starts b.name && b.has f) = true then 0 else s.mem f) = _
    rw [ite_eq_right (fun x => x.2 any)]
    exact p.programs a hb hs f hh

/-- A brick that does not have to end gets no reason to from others. -/
theorem calm_stays {s s' : State} {e : Event} {v : BrickId} (h : Happens s e s') (o : Others s v e)
    (calm : s.ending v = false) : s'.ending v = false := by
  cases h with
  | write _ => exact calm
  | @trapped u _ _ =>
    change (if v = u then true else s.ending v) = false
    have ne : v ≠ u := fun e => o e.symm
    rw [ite_eq_right ne]; exact calm
  | @accepted plan ends _ a =>
    change (s.ending v || ends v) = false
    obtain ⟨named, same, k⟩ := a
    obtain ⟨hn, hs, he⟩ := k v
    rw [calm, Bool.false_or]
    cases e : ends v with
    | false => rfl
    | true =>
      have ⟨b, hb, _, hv⟩ := o
      exact absurd ⟨hn.mpr ⟨b, hb, hv⟩, hs.mpr o⟩ (he.mp e).2
  | halted _ _ => exact calm
  | @ended u _ _ _ =>
    change (if v = u then false else s.ending v) = false
    by_cases e : v = u
    · rw [ite_eq_left e]
    · rw [ite_eq_right e]; exact calm
  | wrote _ => exact calm
  | put _ => exact calm
  | started _ _ _ _ => exact calm

theorem up_stays {s s' : State} {e : Event} {v : BrickId} (h : Happens s e s')
    (calm : s.ending v = false) (hu : s.up v = true) : s'.up v = true := by
  cases h with
  | write _ => exact hu
  | trapped _ => exact hu
  | accepted _ _ => exact hu
  | halted _ _ => exact hu
  | ended must _ =>
    exact end_up.mpr ⟨fun e => by rw [← e, calm] at must; exact Bool.noConfusion must, hu⟩
  | wrote _ => exact hu
  | put _ => exact hu
  | started _ _ _ _ => exact start_up.mpr (.inl hu)

theorem core_stays {s s' : State} {e : Event} {v : BrickId} (g : Good s) (h : Happens s e s')
    (calm : s.ending v = false) {core : Nat} (on : s.hw.on core = some v) :
    s'.hw.on core = some v ∧ ∀ a, s.hw.reaches core a → s'.hw.reaches core a := by
  cases h with
  | write _ => exact ⟨on, fun _ k => k⟩
  | trapped _ => exact ⟨on, fun _ k => k⟩
  | accepted _ _ => exact ⟨on, fun _ k => k⟩
  | @halted c u hc must =>
    refine ⟨?_, fun _ k => k⟩
    change (if core = c then none else s.hw.on core) = some v
    have ne : core ≠ c := fun e => by
      have : u = v := Option.some.inj (hc.symm.trans (e ▸ on))
      rw [this, calm] at must; exact Bool.noConfusion must
    rw [ite_eq_right ne]; exact on
  | ended _ _ => exact ⟨on, fun _ k => k⟩
  | @wrote word kept =>
    refine ⟨on, fun a ⟨x, w⟩ => ⟨x, ?_⟩⟩
    obtain ⟨b, hb, e, up, t, r⟩ := table_in g on
    change Walk word 4 (s.hw.root core) x a
    rw [r] at w ⊢
    exact walk_same (kept _ up) t w (by decide) (by decide) t.root.1 t.root.2.1 t.root.2.2
  | put _ => exact ⟨on, fun _ k => k⟩
  | @started plan starts tables on' root c d1 d2 p =>
    have d : Decided s plan starts := ⟨d1, d2⟩
    cases p.placed core with
    | inl k =>
      refine ⟨k.1.trans on, fun a ⟨x, w⟩ => ⟨x, ?_⟩⟩
      change Walk s.hw.word 4 (root core) x a
      rw [k.2]; exact w
    | inr k =>
      obtain ⟨b, hb, hs, hc, _⟩ := k
      obtain ⟨up, _, a, ha, e, hc'⟩ := g.placed core v on
      have : b.name = v := (core_of_one c hb (keeps g.compared d ha (e ▸ up)) hc hc').trans e
      rw [this] at hs
      exact absurd hs (not_new d up)

/-- A step of others is a step that `v` did not take, also in the model. -/
theorem by_others {s : State} {e : Event} {a : Action} {v : BrickId} (o : Others s v e)
    (hu : s.up v = true) (calm : s.ending v = false) {s' : State} (h : Happens s e s')
    (st : Stands e a) : ByOthers s.machine v a := by
  cases h with
  | write _ => cases st; exact o
  | trapped _ => exact st.elim
  | accepted _ _ => exact st.elim
  | halted _ _ => exact st.elim
  | wrote _ => exact st.elim
  | ended must _ =>
    cases st
    exact fun e => by rw [e, calm] at must; exact Bool.noConfusion must
  | put _ => cases st; trivial
  | @started plan starts _ _ _ _ d1 d2 _ =>
    obtain ⟨r, e, n, _⟩ := st
    subst e
    change r.isNew v = false
    rw [n]
    cases k : starts v with
    | false => rfl
    | true => exact absurd k (not_new ⟨d1, d2⟩ hu)

theorem brick_is_isolated : BrickIsIsolated := by
  intro v s s' r hu calm run
  induction run with
  | nil => exact ⟨hu, calm, fun _ on => ⟨on, fun _ k => k⟩, fun _ h => ⟨h, rfl⟩⟩
  | cons h o _ ih =>
    have g := good r
    have k := ih (.next r h) (up_stays h calm hu) (calm_stays h o calm)
    refine ⟨k.1, k.2.1, fun core on => ?_, fun f hf => ?_⟩
    · have x := core_stays g h calm on
      have y := k.2.2.1 core x.1
      exact ⟨y.1, fun a z => y.2 a (x.2 a z)⟩
    · cases step_of g h with
      | inl q =>
        obtain ⟨a, stands, st⟩ := q
        have p := private_kept _ _ a v f (good_wf g) st (by_others o hu calm h stands) hf
        have q := k.2.2.2 f p.1
        exact ⟨q.1, q.2.trans p.2.2⟩
      | inr q =>
        have q1 := k.2.2.2 f (q.2 ▸ hf)
        exact ⟨q1.1, q1.2.trans (congrArg (fun m => m.mem f) q.2)⟩

theorem usable_is_mapped : UsableIsMapped := by
  intro base len start low high h guest h1 h2 h3 word hw
  have u := h.mp rfl
  cases hw with
  | inl k =>
    obtain ⟨host, _, e⟩ := k
    have : TableSpec.leafBits 1 = 8070450532247928935 := by decide
    rw [this] at e
    clear h h1 h2 h3 u
    omega
  | inr k =>
    refine absurd ?_ k.2
    have e1 := pages u.whole.1
    have e2 := pages u.whole.2.1
    have e3 := pages u.whole.2.2
    have e4 := pages h3
    have r := u.reaches
    have hs : TableSpec.pageSize 1 = 4096 := rfl
    clear k h
    have key : ∃ n, 4096 * n + start = base + guest ∧ guest + 4096 ≤ start + len ∧
        4096 * n + 4096 ≤ 4503599627370496 := by
      clear u
      refine ⟨base / 4096 + guest / 4096 - start / 4096, ?_⟩
      generalize base / 4096 = a at *
      generalize len / 4096 = b at *
      generalize start / 4096 = c at *
      generalize guest / 4096 = d at *
      clear h3
      exact ⟨by omega, by omega, by omega⟩
    obtain ⟨n, k1, k2, k3⟩ := key
    exact ⟨4096 * n, .inl rfl, ⟨by rw [hs]; exact h3, by rw [hs]; exact Nat.mul_mod_right _ _⟩,
      ⟨h1, by rw [hs]; exact k2⟩, k1, by rw [hs]; exact k3⟩

/-! ## The claims say something

Two bricks with one page each start together and each reaches its own page. Then one of
them ends. After that, for each of the main assumptions a machine that breaks it, in which
a brick reaches or finds what it should not. -/

/-- One table per level from `d` on, for the page at `host` that the brick sees at 0. -/
def chainWord (d host a : Nat) : Nat :=
  if a = d then d + 4096 + TableSpec.linkBits 4 else
    if a = d + 4096 then d + 8192 + TableSpec.linkBits 3 else
    if a = d + 8192 then d + 12288 + TableSpec.linkBits 2 else
    if a = d + 12288 then host + TableSpec.leafBits 1 else 0

def chain (d : Nat) : Tables where
  area level := if level = 4 then d else if level = 3 then d + 4096 else
    if level = 2 then d + 8192 else d + 12288
  areaLen _ := 4096
  root := d

def own : Range := ⟨0, 65536, 0⟩
def page (n : Nat) : Range := ⟨4096 * n, 4096, 0⟩
def one (n : Nat) (u : BrickId) (core : Nat) : Brick := ⟨u, [page n], core, 1, fun f => f⟩

theorem four {level : Nat} (l1 : 1 ≤ level) (l4 : level ≤ 4) :
    level = 1 ∨ level = 2 ∨ level = 3 ∨ level = 4 := by omega

theorem chain_zero {d host a : Nat} (h0 : a ≠ d) (h1 : a ≠ d + 4096) (h2 : a ≠ d + 8192)
    (h3 : a ≠ d + 12288) : chainWord d host a = 0 := by
  unfold chainWord
  rw [ite_eq_right h0, ite_eq_right h1, ite_eq_right h2, ite_eq_right h3]

theorem chain_built {d host : Nat} {b : Brick} {r : Range} (hd : d % 4096 = 0)
    (low : d + 16384 ≤ 65536)
    (first : ∀ level, 2 ≤ level → level ≤ 4 → TableSpec.SatisfiesLink level
      ((chain d).area (level - 1)) ((chain d).area (level - 1)) 4096
      (chainWord d host ((chain d).area level)))
    (hr : r ∈ b.ranges)
    (last : TableSpec.SatisfiesLeaf 1 0 r.start r.len r.base (chainWord d host (d + 12288))) :
    Built own (chainWord d host) (chain d) b where
  mine level l1 l4 := by
    clear hd
    rcases four l1 l4 with e | e | e | e <;> subst e
    · exact ⟨Nat.zero_le _, (by omega : d + 12288 + 4096 ≤ 0 + 65536)⟩
    · exact ⟨Nat.zero_le _, (by omega : d + 8192 + 4096 ≤ 0 + 65536)⟩
    · exact ⟨Nat.zero_le _, (by omega : d + 4096 + 4096 ≤ 0 + 65536)⟩
    · exact ⟨Nat.zero_le _, (by omega : d + 4096 ≤ 0 + 65536)⟩
  root := ⟨hd, Nat.le_refl d, Nat.le_refl _⟩
  words level t i l1 l4 h1 h2 h3 hi := by
    have ht : t = (chain d).area level := Nat.le_antisymm (Nat.le_of_add_le_add_right h3) h2
    have area : (chain d).area level = d + 4096 * (4 - level) := by
      rcases four l1 l4 with e | e | e | e <;> subst e <;> rfl
    cases i with
    | succ i =>
      left
      rw [ht, area]
      clear hd ht h1 h2 h3 area
      rcases four l1 l4 with e | e | e | e <;> subst e <;>
        exact chain_zero (by omega) (by omega) (by omega) (by omega)
    | zero =>
      right
      rw [ht]
      by_cases e : level = 1
      · subst e; exact .inl ⟨by decide, r, hr, 0, last⟩
      · have : 2 ≤ level := Nat.lt_of_le_of_ne l1 (fun k => e k.symm)
        exact .inr ⟨this, _, first level this l4⟩

theorem links {d host : Nat} (hd : d % 4096 = 0 ∧ (d + 4096) % 4096 = 0 ∧ (d + 8192) % 4096 = 0 ∧
      (d + 12288) % 4096 = 0) (low : d + 16384 ≤ 65536) :
    ∀ level, 2 ≤ level → level ≤ 4 → TableSpec.SatisfiesLink level
      ((chain d).area (level - 1)) ((chain d).area (level - 1)) 4096
      (chainWord d host ((chain d).area level)) := by
  intro level h2 h4
  have r : TableSpec.reach = 4503599627370496 := rfl
  obtain ⟨d0, d1, d2, d3⟩ := hd
  have n1 : d + 4096 ≠ d := by clear d0 d1 d2 d3; omega
  have n2 : d + 8192 ≠ d ∧ d + 8192 ≠ d + 4096 := by
    clear d0 d1 d2 d3; exact ⟨by omega, by omega⟩
  rcases four (Nat.le_of_succ_le h2) h4 with e | e | e | e <;> subst e
  · exact absurd h2 (by decide)
  · refine .inl ⟨⟨.inl rfl, d3, ⟨Nat.le_refl _, Nat.le_refl _⟩, ?_⟩, ?_⟩
    · change d + 12288 + 4096 ≤ _; clear d0 d1 d2 d3; omega
    · change chainWord d host (d + 8192) = _
      unfold chainWord; rw [ite_eq_right n2.1, ite_eq_right n2.2, ite_eq_left rfl]; rfl
  · refine .inl ⟨⟨.inr (.inl rfl), d2, ⟨Nat.le_refl _, Nat.le_refl _⟩, ?_⟩, ?_⟩
    · change d + 8192 + 4096 ≤ _; clear d0 d1 d2 d3; omega
    · change chainWord d host (d + 4096) = _
      unfold chainWord; rw [ite_eq_right n1, ite_eq_left rfl]; rfl
  · refine .inl ⟨⟨.inr (.inr rfl), d1, ⟨Nat.le_refl _, Nat.le_refl _⟩, ?_⟩, ?_⟩
    · change d + 4096 + 4096 ≤ _; clear d0 d1 d2 d3; omega
    · change chainWord d host d = _
      unfold chainWord; rw [ite_eq_left rfl]; rfl

theorem page16 {d : Nat} (e : chainWord d 65536 (d + 12288) = 65536 + TableSpec.leafBits 1) :
    TableSpec.SatisfiesLeaf 1 0 (page 16).start (page 16).len (page 16).base (chainWord d 65536 (d + 12288)) :=
  .inl ⟨65536, ⟨by decide, by decide, by decide, by decide, by decide⟩, e⟩

theorem page17 {d : Nat} (e : chainWord d 69632 (d + 12288) = 69632 + TableSpec.leafBits 1) :
    TableSpec.SatisfiesLeaf 1 0 (page 17).start (page 17).len (page 17).base (chainWord d 69632 (d + 12288)) :=
  .inl ⟨69632, ⟨by decide, by decide, by decide, by decide, by decide⟩, e⟩

/-- The tables of brick 1 from 4096 on, and those of brick 2 from 20480 on, which lead to
    the page at `host`. -/
def words (host a : Nat) : Nat := if a < 20480 then chainWord 4096 65536 a else chainWord 20480 host a

theorem chain_has {d a : Nat} (h : (chain d).has a) : d ≤ a ∧ a < d + 16384 := by
  obtain ⟨level, l1, l4, k⟩ := h
  rcases four l1 l4 with e | e | e | e <;> subst e
  · have k1 : d + 12288 ≤ a ∧ a < d + 12288 + 4096 := k
    exact ⟨by omega, by omega⟩
  · have k1 : d + 8192 ≤ a ∧ a < d + 8192 + 4096 := k
    exact ⟨by omega, by omega⟩
  · have k1 : d + 4096 ≤ a ∧ a < d + 4096 + 4096 := k
    exact ⟨by omega, by omega⟩
  · have k1 : d ≤ a ∧ a < d + 4096 := k
    exact ⟨by omega, by omega⟩

theorem built_one (host : Nat) : Built own (words host) (chain 4096) (one 16 1 0) :=
  built_word (fun a h => ite_eq_left (chain_has h).2)
    (chain_built (by decide) (by decide) (links (by decide) (by decide)) (.head _) (page16 (by decide)))

theorem built_two : Built own (words 69632) (chain 20480) (one 17 2 1) :=
  built_word (fun a h => ite_eq_right (Nat.not_lt.mpr (chain_has h).1))
    (chain_built (by decide) (by decide) (links (by decide) (by decide)) (.head _) (page17 (by decide)))

theorem built_same : Built own (words 65536) (chain 20480) (one 16 2 1) :=
  built_word (fun a h => ite_eq_right (Nat.not_lt.mpr (chain_has h).1))
    (chain_built (by decide) (by decide) (links (by decide) (by decide)) (.head _) (page16 (by decide)))

theorem Walk.next {word : Nat → Nat} {l t g h n : Nat} (hp : present (entry word (l + 2) t g))
    (hl : ¬ large (entry word (l + 2) t g)) (e : address (entry word (l + 2) t g) = n)
    (w : Walk word (l + 1) n g h) : Walk word (l + 2) t g h := .down hp hl (by rw [e]; exact w)

theorem walk_one : Walk (words 69632) 4 4096 0 65536 :=
  .next (n := 8192) (by unfold present; decide) (by unfold large; decide) (by decide)
    (.next (n := 12288) (by unfold present; decide) (by unfold large; decide) (by decide)
      (.next (n := 16384) (by unfold present; decide) (by unfold large; decide) (by decide)
        (.small (by unfold present; decide))))

theorem walk_two : Walk (words 69632) 4 20480 0 69632 :=
  .next (n := 24576) (by unfold present; decide) (by unfold large; decide) (by decide)
    (.next (n := 28672) (by unfold present; decide) (by unfold large; decide) (by decide)
      (.next (n := 32768) (by unfold present; decide) (by unfold large; decide) (by decide)
        (.small (by unfold present; decide))))

theorem walk_same_one : Walk (words 65536) 4 4096 0 65536 :=
  .next (n := 8192) (by unfold present; decide) (by unfold large; decide) (by decide)
    (.next (n := 12288) (by unfold present; decide) (by unfold large; decide) (by decide)
      (.next (n := 16384) (by unfold present; decide) (by unfold large; decide) (by decide)
        (.small (by unfold present; decide))))

theorem walk_same_two : Walk (words 65536) 4 20480 0 65536 :=
  .next (n := 24576) (by unfold present; decide) (by unfold large; decide) (by decide)
    (.next (n := 28672) (by unfold present; decide) (by unfold large; decide) (by decide)
      (.next (n := 32768) (by unfold present; decide) (by unfold large; decide) (by decide)
        (.small (by unfold present; decide))))

theorem walk_over : Walk (chainWord 4096 69632) 4 4096 0 69632 :=
  .next (n := 8192) (by unfold present; decide) (by unfold large; decide) (by decide)
    (.next (n := 12288) (by unfold present; decide) (by unfold large; decide) (by decide)
      (.next (n := 16384) (by unfold present; decide) (by unfold large; decide) (by decide)
        (.small (by unfold present; decide))))

def twoPlan : Plan := ⟨[one 16 1 0, one 17 2 1], 1⟩
def both (u : BrickId) : Bool := decide (u = 1) || decide (u = 2)
def twoTables (u : BrickId) : Tables := if u = 1 then chain 4096 else chain 20480
def programs (f : Frame) : Bool := decide (f = 16) || decide (f = 17)
def nothing : Frame → Bool := fun _ => false

/-- Core 0 runs brick 1 and core 1 runs brick 2. -/
def twoCores (host : Nat) : Hardware where
  word := words host
  on c := if c = 0 then some 1 else if c = 1 then some 2 else none
  root c := if c = 0 then 4096 else 20480

def booted : State where
  own := own
  usable := [⟨0, 1048576, 0⟩]
  cores := 8
  plan := ⟨[], 0⟩
  up _ := false
  ending _ := false
  left _ := false
  tables := twoTables
  mem _ := 0
  hw := ⟨fun _ => 0, fun _ => none, fun _ => 20480⟩

/-- The programs and the tables are in place, and nothing runs yet. -/
def filled (host : Nat) : State :=
  { booted.afterPut programs id with hw := { booted.hw with word := words host } }

def start (s : State) (plan : Plan) : State :=
  s.afterStart plan both twoTables (twoCores 0).on (twoCores 0).root

def running : State := start (filled 69632) twoPlan

theorem for_two {P : Brick → Prop} {a b : Brick} (ha : P a) (hb : P b) : ∀ x ∈ [a, b], P x := by
  intro x hx
  cases hx with
  | head => exact ha
  | tail _ hx => cases hx with
    | head => exact hb
    | tail _ hx => cases hx

theorem for_one {P : Range → Prop} {a : Range} (ha : P a) : ∀ x ∈ [a], P x := by
  intro x hx
  cases hx with
  | head => exact ha
  | tail _ hx => cases hx

theorem apart_of {a al b bl : Nat} (h : a + al ≤ b ∨ b + bl ≤ a) :
    RegionSpec.SatisfiesDisjoint a al b bl true :=
  ⟨fun _ ⟨_, h1, h2⟩ => by omega, fun h => Bool.noConfusion h⟩

theorem two_compared {s : State} (o : s.own = own) (u : s.usable = [⟨0, 1048576, 0⟩]) (c : s.cores = 8) :
    Compared s twoPlan where
  names := for_two (for_two (fun _ => rfl) (fun h => absurd h (by decide)))
    (for_two (fun h => absurd h (by decide)) (fun _ => rfl))
  usable := by
    rw [u]
    exact for_two
      (for_one ⟨_, .head _, ⟨fun _ => ⟨by decide, by decide, by decide, by decide, by decide⟩, fun _ => rfl⟩⟩)
      (for_one ⟨_, .head _, ⟨fun _ => ⟨by decide, by decide, by decide, by decide, by decide⟩, fun _ => rfl⟩⟩)
  ownKept := by rw [o]; exact for_two (for_one (apart_of (by decide))) (for_one (apart_of (by decide)))
  apart := for_two
    (for_two (fun h => absurd rfl h) (fun _ => for_one (for_one (apart_of (by decide)))))
    (for_two (fun _ => for_one (for_one (apart_of (by decide)))) (fun h => absurd rfl h))
  coresExist := by
    rw [c]; exact for_two ⟨fun _ => by decide, fun _ => rfl⟩ ⟨fun _ => by decide, fun _ => rfl⟩
  coresApart := for_two
    (for_two (fun h => absurd rfl h) (fun _ => apart_of (by decide)))
    (for_two (fun _ => apart_of (by decide)) (fun h => absurd rfl h))

theorem both_iff {u : BrickId} : both u = true ↔ ∃ b ∈ twoPlan.bricks, b.name = u := by
  constructor
  · intro h
    cases (Bool.or_eq_true _ _ ▸ h : decide (u = 1) = true ∨ decide (u = 2) = true) with
    | inl h => exact ⟨_, .head _, (of_decide_eq_true h).symm⟩
    | inr h => exact ⟨_, .tail _ (.head _), (of_decide_eq_true h).symm⟩
  · intro ⟨b, hb, e⟩
    subst e
    exact for_two (P := fun b => both b.name = true) rfl rfl b hb

/-- At boot no plan is in force, so every brick of the first plan starts. -/
theorem two_decided {s : State} (p : s.plan.bricks = []) (up : ∀ u, s.up u = false) :
    Decided s twoPlan both := by
  have no : ∀ {u}, ¬ s.keeps twoPlan u := fun ⟨_, _, h, _⟩ => by
    rw [p] at h; exact List.not_mem_nil h
  refine ⟨⟨both, fun _ => false, fun u => ⟨both_iff, ⟨fun h => Bool.noConfusion h, fun h => (no h).elim⟩, ?_⟩⟩,
    both, fun _ => false, fun u => ⟨both_iff, ⟨fun h => Bool.noConfusion h, fun h => (no h).elim⟩, ?_⟩⟩
  · rw [up u]; exact ⟨fun h => Bool.noConfusion h, fun h => Bool.noConfusion h.1⟩
  · exact ⟨fun h => ⟨h, .inl rfl⟩, fun h => h.1⟩

theorem two_placed (core : Nat) :
    ((twoCores 0).on core = none ∧ (twoCores 0).root core = 20480) ∨
    ∃ b ∈ twoPlan.bricks, both b.name = true ∧ b.hasCore core ∧ (twoCores 0).on core = some b.name ∧
      (twoCores 0).root core = (twoTables b.name).root := by
  by_cases c0 : core = 0
  · subst c0; exact .inr ⟨_, .head _, rfl, ⟨by decide, by decide⟩, rfl, rfl⟩
  · by_cases c1 : core = 1
    · subst c1; exact .inr ⟨_, .tail _ (.head _), rfl, ⟨by decide, by decide⟩, rfl, rfl⟩
    · left
      constructor
      · change (if core = 0 then some 1 else if core = 1 then some 2 else none) = none
        rw [ite_eq_right c0, ite_eq_right c1]
      · change (if core = 0 then 4096 else 20480) = 20480
        rw [ite_eq_right c0]

theorem one_page {n f : Nat} (h : 4096 * n ≤ f * 4096 ∧ f * 4096 + 4096 ≤ 4096 * n + 4096) : f = n := by
  omega

theorem one_has {n u c : Nat} {f : Frame} (h : (one n u c).has f = true) : f = n := by
  obtain ⟨r, hr, h1⟩ := brick_has.mp h
  have : r = page n := for_one (P := fun r => r = page n) rfl r hr
  subst this
  exact one_page (range_covers.mp h1)

theorem program_there {f : Frame} (h : f = 16 ∨ f = 17) : (filled 69632).mem f = f := by
  rcases h with e | e <;> subst e <;> rfl

theorem running_reachable : Reachable running := by
  have b : Booted booted := ⟨⟨rfl, fun _ => ⟨rfl, rfl⟩⟩, fun _ => rfl, fun _ _ _ => rfl⟩
  have d : Decided (filled 69632) twoPlan both := two_decided rfl fun _ => rfl
  refine .next (e := .started twoPlan both) (.next (e := .wrote (words 69632))
    (.next (e := .put programs id) (.boot b) (.put fun f h => ?_)) (.wrote fun _ h => Bool.noConfusion h))
    (.started (two_compared rfl rfl rfl) d.ends d.starts
      ⟨for_two (fun _ => built_one _) (fun _ => built_two), two_placed, ?_⟩)
  · have : f = 16 ∨ f = 17 :=
      (Bool.or_eq_true _ _ ▸ h : decide (f = 16) = true ∨ decide (f = 17) = true).imp
        of_decide_eq_true of_decide_eq_true
    rcases this with e | e <;> subst e <;> exact .inl (by decide)
  · exact for_two (fun _ f h => program_there (.inl (one_has h))) (fun _ f h => program_there (.inr (one_has h)))

theorem one_reaches : running.reaches 1 16 := ⟨0, 65536, rfl, ⟨0, walk_one⟩, by decide⟩
theorem two_reaches : running.reaches 2 17 := ⟨1, 69632, rfl, ⟨0, walk_two⟩, by decide⟩

/-- Brick 1 writes and does something forbidden. Its core stops, and it ends and leaves
    nothing. -/
def after : State :=
  (({ running with
      mem := fun g => if g = 16 then 5 else running.mem g
      ending := fun w => if w = 1 then true else running.ending w } : State).afterHalt 0).afterEnd 1 nothing

/-- Two bricks run, each reaches its own page with its program in it. Then brick 1 writes
    and ends. Its page is wiped, and brick 2 still has its program. -/
theorem bridge_nonvacuous : ∃ s, Reachable s ∧ s.reaches 1 16 ∧ s.reaches 2 17 ∧ s.mem 16 = 16 ∧
    s.mem 17 = 17 ∧ ∃ s', OthersRun 2 s s' ∧ s'.up 1 = false ∧ s'.mem 16 = 0 ∧ s'.mem 17 = 17 ∧
      s'.reaches 2 17 := by
  refine ⟨running, running_reachable, one_reaches, two_reaches, by decide, by decide, after, ?_,
    rfl, by decide, by decide, ⟨1, 69632, rfl, ⟨0, walk_two⟩, by decide⟩⟩
  refine .cons (e := .write 1 16 5) (.write one_reaches) (fun h => absurd h (by decide))
    (.cons (e := .trapped 1) (.trapped (core := 0) rfl) (fun h => absurd h (by decide))
      (.cons (e := .halted 0) (.halted (u := 1) rfl rfl) trivial
        (.cons (e := .ended 1 nothing) (.ended rfl fun c => ?_) trivial .nil)))
  change (if c = 0 then none else if c = 0 then some 1 else if c = 1 then some 2 else none) ≠ some 1
  by_cases c0 : c = 0
  · rw [ite_eq_left c0]; exact fun h => nomatch h
  · rw [ite_eq_right c0, ite_eq_right c0]
    by_cases c1 : c = 1
    · rw [ite_eq_left c1]; exact fun h => absurd (Option.some.inj h) (by decide)
    · rw [ite_eq_right c1]; exact fun h => nomatch h

/-- W1: a plan that gives one page to two bricks. The tables and the cores are right. -/
def samePage : Plan := ⟨[one 16 1 0, one 16 2 1], 1⟩

theorem comparison_is_needed :
    (∀ b ∈ samePage.bricks, Built own (words 65536) (twoTables b.name) b) ∧
    let s := start (filled 65536) samePage
    s.reaches 1 16 ∧ s.reaches 2 16 :=
  ⟨for_two (built_one _) built_same, ⟨0, 65536, rfl, ⟨0, walk_same_one⟩, by decide⟩,
    ⟨1, 65536, rfl, ⟨0, walk_same_two⟩, by decide⟩⟩

/-- W2: the plan and the tables of the new brick 2 are right, but they were built where
    those of the running brick 1 are. Now brick 1 reaches the page of brick 2. -/
theorem own_table_memory_is_needed :
    Built own (chainWord 4096 69632) (chain 4096) (one 17 2 1) ∧
    let s : State := { running with hw := { running.hw with word := chainWord 4096 69632 } }
    Compared s s.plan ∧ s.reaches 1 17 ∧ s.machine.owner 17 = .brick 2 :=
  ⟨chain_built (by decide) (by decide) (links (by decide) (by decide)) (.head _) (page17 (by decide)),
    two_compared rfl rfl rfl, ⟨0, 69632, rfl, ⟨0, walk_over⟩, by decide⟩, by decide⟩

/-- W3: all is right, but the core of brick 2 starts at the tables of brick 1. -/
theorem own_root_is_needed :
    let s : State := { running with hw := { running.hw with root := fun _ => 4096 } }
    Compared s s.plan ∧ (∀ b ∈ s.plan.bricks, Built s.own s.hw.word (s.tables b.name) b) ∧
      s.reaches 1 16 ∧ s.reaches 2 16 :=
  ⟨two_compared rfl rfl rfl, for_two (built_one _) built_two,
    ⟨0, 65536, rfl, ⟨0, walk_one⟩, by decide⟩, ⟨1, 65536, rfl, ⟨0, walk_one⟩, by decide⟩⟩

/-- W4: the monitor calls brick 1 ended while its core still runs. The brick reaches
    memory that is free for the next one. -/
theorem halt_is_needed :
    let s := running.afterEnd 1 nothing
    s.reaches 1 16 ∧ s.machine.owner 16 = .free :=
  ⟨⟨0, 65536, rfl, ⟨0, walk_one⟩, by decide⟩, by decide⟩

/-- W5: nobody checked the programs. The new brick finds something else than the plan
    names. -/
theorem program_check_is_needed :
    let s := start { booted with hw := { booted.hw with word := words 69632 } } twoPlan
    s.reaches 1 16 ∧ s.mem 16 ≠ (one 16 1 0).image 16 :=
  ⟨⟨0, 65536, rfl, ⟨0, walk_one⟩, by decide⟩, by decide⟩

end Wall.Bridge
