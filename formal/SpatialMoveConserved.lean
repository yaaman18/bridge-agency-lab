import Mathlib.Data.ZMod.Basic
import Mathlib.Data.Finset.Card
import Mathlib.Algebra.BigOperators.Group.Finset.Basic
import Mathlib.Algebra.BigOperators.Ring.Finset
import Mathlib.Tactic.Linarith
import Mathlib.Tactic.Ring

/-!
# P2-2 Conserved Main-Component Translation on 24x24 Torus (`S95-3`)

Design document: `discussion/notes/D-S95-3-SPATIAL-REDESIGN.md` (r1.1, §2.3–§2.4).
Approval: `discussion/decisions-log.md` #100 (`S95-3-1`..`S95-3-5`).

Canonical order: statements first (`sh formal/check.sh`) -> `sorry`-free proofs -> Julia implementation.
Existing `formal/*.lean`, `core/`, `rust/`, and `~/bridge-protocol/` are untouched.
`phenomenal_claim` is not touched (`:not_certified` fixed).
-/

namespace BridgeLab.SpatialMoveConserved

open Finset BigOperators

/-- 24x24 periodic torus site. -/
abbrev Site := ZMod 24 × ZMod 24

/-- Torus translation by integer velocity `(vx, vy)`. -/
def torusShift (vx vy : ℤ) (p : Site) : Site :=
  (p.1 + (vx : ZMod 24), p.2 + (vy : ZMod 24))

/-- 4-neighbor adjacency on the 24x24 torus. -/
def adj4 (p q : Site) : Prop :=
  (p.1 = q.1 ∧ (q.2 = p.2 + 1 ∨ p.2 = q.2 + 1)) ∨
  (p.2 = q.2 ∧ (q.1 = p.1 + 1 ∨ p.1 = q.1 + 1))

/-- 5-bit control output `(ctl_E, ctl_W, ctl_S, ctl_N, ctl_5)`. -/
structure Ctl5 where
  ctlE : Bool
  ctlW : Bool
  ctlS : Bool
  ctlN : Bool
  ctl5 : Bool
  deriving DecidableEq, Repr

/-- Convert `Bool` to `ℤ` (`false ↦ 0`, `true ↦ 1`). -/
def b2i (b : Bool) : ℤ := if b then 1 else 0

/-- P2-2 control semantics: `ctl_5 = true` is a brake `(0, 0)`; otherwise net `(E-W, S-N)`. -/
def ctlToVel (c : Ctl5) : ℤ × ℤ :=
  if c.ctl5 then (0, 0)
  else (b2i c.ctlE - b2i c.ctlW, b2i c.ctlS - b2i c.ctlN)

/-- L1 norm of velocity vector. -/
def velL1 (v : ℤ × ℤ) : ℕ := v.1.natAbs + v.2.natAbs

/-- Standard NOCTL control output `(1,1,1,1,0)`. -/
def ctlNOCTL : Ctl5 := ⟨true, true, true, true, false⟩

/-- Standard STATIC_HOLD control output `(0,0,0,0,0)`. -/
def ctlStaticHold : Ctl5 := ⟨false, false, false, false, false⟩

/-- Pass 1 debit units: `min(q[i], l1)` on `compMain`, `0` outside. -/
def pass1Unit (q : Site → ℕ) (l1 : ℕ) (compMain : Finset Site) (i : Site) : ℕ :=
  if i ∈ compMain then min (q i) l1 else 0

/-- Pass 2 debit units over an ordered duplicate-free list of sites. -/
def pass2List (cap : Site → ℕ) : List Site → ℕ → (Site → ℕ)
  | [], _ => fun _ => 0
  | x :: xs, rem =>
      let t := min (cap x) rem
      Function.update (pass2List cap xs (rem - t)) x t

/-- Combined 2-pass allocation function on `compMain` given an ordered site list `xs`. -/
def twoPassAlloc (q : Site → ℕ) (l1 : ℕ) (compMain : Finset Site) (xs : List Site) (need : ℕ)
    (i : Site) : ℕ :=
  let u1 := pass1Unit q l1 compMain
  let rem0 := need - ∑ j ∈ compMain, u1 j
  let cap := fun j => q j - u1 j
  u1 i + pass2List cap xs rem0 i

/-- Abstract rational world state for the conserved main-component move step. -/
structure WorldState where
  A : Site → ℚ
  B : Site → ℚ
  port : ℚ
  body : Finset Site

/-- Single-step conserved main-component move transition (unified across all branches). -/
noncomputable def moveStep
    (w : WorldState) (compMain : Finset Site) (xs : List Site)
    (q : Site → ℕ) (unitCost : ℚ) (c : Ctl5) (portExact : Bool) : WorldState :=
  let v := ctlToVel c
  let l1 := velL1 v
  let need := l1 * compMain.card
  let shifted := compMain.image (torusShift v.1 v.2)
  let others := w.body \ compMain
  if _ : l1 ≠ 0 ∧ compMain.Nonempty ∧ Disjoint shifted others ∧
         need ≤ ∑ i ∈ compMain, q i ∧ portExact = true then
    let u := twoPassAlloc q l1 compMain xs need
    let d : Site → ℚ := fun i => (u i : ℚ) * unitCost
    let B' : Site → ℚ := fun j =>
      if j ∈ shifted then
        let src := torusShift (-v.1) (-v.2) j
        w.B src - d src
      else if j ∈ others then
        w.B j
      else
        0
    { A := w.A
      B := B'
      port := w.port + (need : ℚ) * unitCost
      body := others ∪ shifted }
  else
    w

/-- Total matter in a world state: `sum A + sum B + port`. -/
def totalMatter (w : WorldState) : ℚ :=
  (∑ i : Site, w.A i) + (∑ i : Site, w.B i) + w.port

/-! ### Helper lemmas -/

private lemma torusShift_left_inv (vx vy : ℤ) (p : Site) :
    torusShift (-vx) (-vy) (torusShift vx vy p) = p := by
  rcases p with ⟨x, y⟩
  simp only [torusShift, Int.cast_neg, Prod.mk.injEq]
  constructor <;> ring

private lemma torusShift_right_inv (vx vy : ℤ) (p : Site) :
    torusShift vx vy (torusShift (-vx) (-vy) p) = p := by
  rcases p with ⟨x, y⟩
  simp only [torusShift, Int.cast_neg, Prod.mk.injEq]
  constructor <;> ring

private lemma zmod_add_one_iff (a b c : ZMod 24) :
    b + c = a + c + 1 ↔ b = a + 1 := by
  constructor
  · intro h
    have h1 : b + c = (a + 1) + c := by rw [h]; ring
    exact add_right_cancel h1
  · intro h
    rw [h]; ring

/-- Theorem 1: `torusShift vx vy` is bijective with inverse `torusShift (-vx) (-vy)`
and preserves 4-neighbor adjacency. -/
theorem torus_shift_bijective (vx vy : ℤ) :
    Function.Bijective (torusShift vx vy) ∧
    (∀ p, torusShift (-vx) (-vy) (torusShift vx vy p) = p) ∧
    (∀ p, torusShift vx vy (torusShift (-vx) (-vy) p) = p) ∧
    (∀ p q, adj4 p q ↔ adj4 (torusShift vx vy p) (torusShift vx vy q)) := by
  refine ⟨?_, torusShift_left_inv vx vy, torusShift_right_inv vx vy, ?_⟩
  · exact Function.bijective_iff_has_inverse.mpr
      ⟨torusShift (-vx) (-vy), torusShift_left_inv vx vy, torusShift_right_inv vx vy⟩
  · intro ⟨x1, y1⟩ ⟨x2, y2⟩
    simp only [adj4, torusShift, add_right_cancel_iff, zmod_add_one_iff]

private lemma pass2List_not_mem (cap : Site → ℕ) (xs : List Site) (rem : ℕ)
    {i : Site} (hi : i ∉ xs) : pass2List cap xs rem i = 0 := by
  induction xs generalizing rem with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.mem_cons, not_or] at hi
    simp only [pass2List, Function.update_of_ne hi.1]
    exact ih _ hi.2

private lemma pass2List_le (cap : Site → ℕ) (xs : List Site) (rem : ℕ)
    (hnd : xs.Nodup) (i : Site) : pass2List cap xs rem i ≤ cap i := by
  induction xs generalizing rem with
  | nil => exact Nat.zero_le _
  | cons x xs ih =>
    rcases List.nodup_cons.mp hnd with ⟨_, hnd'⟩
    simp only [pass2List]
    by_cases hix : i = x
    · subst hix
      simp only [Function.update_self]
      exact Nat.min_le_left _ _
    · simp only [Function.update_of_ne hix]
      exact ih _ hnd'

private lemma pass2List_sum (cap : Site → ℕ) (xs : List Site) (rem : ℕ)
    (hnd : xs.Nodup) :
    (xs.map (pass2List cap xs rem)).sum = min (xs.map cap).sum rem := by
  induction xs generalizing rem with
  | nil => simp [pass2List]
  | cons x xs ih =>
    rcases List.nodup_cons.mp hnd with ⟨hx, hnd'⟩
    simp only [pass2List, List.map_cons, List.sum_cons, Function.update_self]
    have hmap : xs.map (Function.update (pass2List cap xs (rem - min (cap x) rem)) x (min (cap x) rem)) =
        xs.map (pass2List cap xs (rem - min (cap x) rem)) := by
      apply List.map_congr_left
      intro y hy
      have hyx : y ≠ x := fun h => hx (h ▸ hy)
      exact Function.update_of_ne hyx _ _
    rw [hmap, ih (rem - min (cap x) rem) hnd']
    omega

private lemma finset_sum_eq_list_map_sum (f : Site → ℕ) (compMain : Finset Site) (xs : List Site)
    (h_nodup : xs.Nodup) (h_mem : ∀ i, i ∈ xs ↔ i ∈ compMain) :
    ∑ i ∈ compMain, f i = (xs.map f).sum := by
  have hset : xs.toFinset = compMain := by
    ext i
    simp [h_mem i]
  rw [← hset, List.sum_toFinset f h_nodup]

/-- Theorem 2: Under `need = l1 * compMain.card` and `need ≤ ∑ i ∈ compMain, q i`,
the 2-pass allocation on a duplicate-free enumeration `xs` of `compMain` satisfies:
`∀ i ∈ compMain, u i ≤ q i`, `∀ i ∉ compMain, u i = 0`, and `∑ i ∈ compMain, u i = need`. -/
theorem two_pass_allocation_valid
    (q : Site → ℕ) (l1 : ℕ) (compMain : Finset Site) (xs : List Site)
    (h_nodup : xs.Nodup) (h_mem : ∀ i, i ∈ xs ↔ i ∈ compMain)
    (h_suff : l1 * compMain.card ≤ ∑ i ∈ compMain, q i) :
    let u := twoPassAlloc q l1 compMain xs (l1 * compMain.card)
    (∀ i ∈ compMain, u i ≤ q i) ∧
    (∀ i ∉ compMain, u i = 0) ∧
    (∑ i ∈ compMain, u i = l1 * compMain.card) := by
  dsimp only [twoPassAlloc]
  set u1 := pass1Unit q l1 compMain
  set need := l1 * compMain.card
  set rem0 := need - ∑ j ∈ compMain, u1 j
  set cap := fun j => q j - u1 j
  have hu1_le_q : ∀ i ∈ compMain, u1 i ≤ q i := by
    intro i hi
    simp only [u1, pass1Unit, if_pos hi]
    exact Nat.min_le_left _ _
  have hu1_le_l1 : ∀ i ∈ compMain, u1 i ≤ l1 := by
    intro i hi
    simp only [u1, pass1Unit, if_pos hi]
    exact Nat.min_le_right _ _
  have hsum_u1_le_need : ∑ j ∈ compMain, u1 j ≤ need := by
    calc ∑ j ∈ compMain, u1 j
        ≤ ∑ _j ∈ compMain, l1 := Finset.sum_le_sum hu1_le_l1
      _ = compMain.card * l1 := by simp
      _ = l1 * compMain.card := Nat.mul_comm _ _
  have hsum_u1_add_cap : (∑ j ∈ compMain, u1 j) + (∑ j ∈ compMain, cap j) = ∑ j ∈ compMain, q j := by
    rw [← Finset.sum_add_distrib]
    apply Finset.sum_congr rfl
    intro i hi
    have hle := hu1_le_q i hi
    dsimp only [cap]
    omega
  refine ⟨?_, ?_, ?_⟩
  · intro i hi
    have hle1 := hu1_le_q i hi
    have hle2 := pass2List_le cap xs rem0 h_nodup i
    dsimp only [cap] at hle2 ⊢
    omega
  · intro i hi
    have hu1_zero : u1 i = 0 := by simp [u1, pass1Unit, hi]
    have hixs : i ∉ xs := fun h => hi ((h_mem i).mp h)
    have hu2_zero : pass2List cap xs rem0 i = 0 := pass2List_not_mem cap xs rem0 hixs
    omega
  · rw [Finset.sum_add_distrib]
    rw [finset_sum_eq_list_map_sum (pass2List cap xs rem0) compMain xs h_nodup h_mem]
    rw [pass2List_sum cap xs rem0 h_nodup]
    rw [← finset_sum_eq_list_map_sum cap compMain xs h_nodup h_mem]
    have hrem_le_cap : rem0 ≤ ∑ j ∈ compMain, cap j := by omega
    rw [Nat.min_eq_right hrem_le_cap]
    omega

/-- Theorem 3: Unified across all branches (successful move, stationary, empty, collision,
insufficient energy, port exactness failure), `moveStep` strictly conserves total matter. -/
theorem move_step_conserves_total_matter
    (w : WorldState) (compMain : Finset Site) (xs : List Site)
    (q : Site → ℕ) (unitCost : ℚ) (c : Ctl5) (portExact : Bool)
    (h_sub : compMain ⊆ w.body)
    (h_zero : ∀ i ∉ w.body, w.B i = 0)
    (h_nodup : xs.Nodup) (h_mem : ∀ i, i ∈ xs ↔ i ∈ compMain) :
    totalMatter (moveStep w compMain xs q unitCost c portExact) = totalMatter w := by
  unfold moveStep totalMatter
  dsimp only
  split_ifs with h
  · rcases h with ⟨_, _, hdisj, hsuff, _⟩
    set v := ctlToVel c
    set l1 := velL1 v
    set need := l1 * compMain.card
    set shifted := compMain.image (torusShift v.1 v.2)
    set others := w.body \ compMain
    set u := twoPassAlloc q l1 compMain xs need
    set d : Site → ℚ := fun i => (u i : ℚ) * unitCost
    set B' : Site → ℚ := fun j =>
      if j ∈ shifted then
        let src := torusShift (-v.1) (-v.2) j
        w.B src - d src
      else if j ∈ others then
        w.B j
      else
        0
    have h_alloc := two_pass_allocation_valid q l1 compMain xs h_nodup h_mem hsuff
    have h_u_sum : ∑ i ∈ compMain, u i = need := h_alloc.2.2
    have h_d_sum : ∑ i ∈ compMain, d i = (need : ℚ) * unitCost := by
      calc ∑ i ∈ compMain, d i
          = ∑ i ∈ compMain, (u i : ℚ) * unitCost := rfl
        _ = (∑ i ∈ compMain, (u i : ℚ)) * unitCost := by rw [Finset.sum_mul]
        _ = ((∑ i ∈ compMain, u i : ℕ) : ℚ) * unitCost := by rw [Nat.cast_sum]
        _ = (need : ℚ) * unitCost := by rw [h_u_sum]
    have h_B'_support : ∑ j : Site, B' j = ∑ j ∈ others ∪ shifted, B' j := by
      symm
      apply Finset.sum_subset (Finset.subset_univ _)
      intro j _ hj
      simp only [Finset.mem_union, not_or] at hj
      simp only [B', if_neg hj.2, if_neg hj.1]
    have h_B'_union : ∑ j ∈ others ∪ shifted, B' j =
        (∑ j ∈ others, B' j) + (∑ j ∈ shifted, B' j) :=
      Finset.sum_union hdisj.symm
    have h_B'_others : ∑ j ∈ others, B' j = ∑ j ∈ others, w.B j := by
      apply Finset.sum_congr rfl
      intro j hj
      have hj_not_sh : j ∉ shifted := Finset.disjoint_right.mp hdisj hj
      simp only [B', if_neg hj_not_sh, if_pos hj]
    have h_inj : Set.InjOn (torusShift v.1 v.2) (compMain : Set Site) := by
      intro x _ y _ hxy
      exact (torus_shift_bijective v.1 v.2).1.1 hxy
    have h_B'_shifted : ∑ j ∈ shifted, B' j =
        (∑ i ∈ compMain, w.B i) - (∑ i ∈ compMain, d i) := by
      calc ∑ j ∈ shifted, B' j
          = ∑ j ∈ compMain.image (torusShift v.1 v.2),
              (w.B (torusShift (-v.1) (-v.2) j) - d (torusShift (-v.1) (-v.2) j)) := by
                apply Finset.sum_congr rfl
                intro j hj
                simp only [B', if_pos hj]
        _ = ∑ i ∈ compMain,
              (w.B (torusShift (-v.1) (-v.2) (torusShift v.1 v.2 i)) -
               d (torusShift (-v.1) (-v.2) (torusShift v.1 v.2 i))) :=
                Finset.sum_image h_inj
        _ = ∑ i ∈ compMain, (w.B i - d i) := by
                apply Finset.sum_congr rfl
                intro i _
                rw [torusShift_left_inv v.1 v.2 i]
        _ = (∑ i ∈ compMain, w.B i) - (∑ i ∈ compMain, d i) := Finset.sum_sub_distrib _ _
    have h_body_split : (∑ j ∈ others, w.B j) + (∑ i ∈ compMain, w.B i) = ∑ i ∈ w.body, w.B i := by
      rw [← Finset.sum_union Finset.sdiff_disjoint, Finset.sdiff_union_of_subset h_sub]
    have h_B_support : ∑ i : Site, w.B i = ∑ i ∈ w.body, w.B i := by
      symm
      apply Finset.sum_subset (Finset.subset_univ _)
      intro i _ hi
      exact h_zero i hi
    have h_B'_eq : ∑ j : Site, B' j = (∑ i : Site, w.B i) - (need : ℚ) * unitCost := by
      rw [h_B'_support, h_B'_union, h_B'_others, h_B'_shifted, h_d_sum, h_B_support]
      linarith [h_body_split]
    dsimp only
    rw [h_B'_eq]
    ring
  · rfl

/-- Theorem 4: Support and existence threshold `θ` preservation across all branches.
In the move branch, `B'` is `≥ θ` on `T(compMain)`, unchanged on `body \ compMain`,
and `0` outside `body'`. In all non-move branches, `moveStep` is identity. -/
theorem move_step_preserves_support_and_exist
    (w : WorldState) (compMain : Finset Site) (xs : List Site)
    (q : Site → ℕ) (unitCost θ : ℚ) (c : Ctl5) (portExact : Bool)
    (h_exist : ∀ i ∈ w.body, θ ≤ w.B i)
    (h_zero : ∀ i ∉ w.body, w.B i = 0)
    (h_unit : 0 ≤ unitCost)
    (h_q_bound : ∀ i ∈ compMain, (q i : ℚ) * unitCost ≤ w.B i - θ)
    (h_nodup : xs.Nodup) (h_mem : ∀ i, i ∈ xs ↔ i ∈ compMain) :
    let w' := moveStep w compMain xs q unitCost c portExact
    let v := ctlToVel c
    let shifted := compMain.image (torusShift v.1 v.2)
    let others := w.body \ compMain
    (∀ j ∈ w'.body, θ ≤ w'.B j) ∧
    (∀ j ∉ w'.body, w'.B j = 0) ∧
    (∀ j ∈ others, w'.B j = w.B j) ∧
    (w' = w ∨ (w'.body = others ∪ shifted ∧ ∀ j ∈ shifted, θ ≤ w'.B j)) := by
  dsimp only [moveStep]
  split_ifs with h
  · rcases h with ⟨_, _, hdisj, hsuff, _⟩
    set v := ctlToVel c
    set l1 := velL1 v
    set need := l1 * compMain.card
    set shifted := compMain.image (torusShift v.1 v.2)
    set others := w.body \ compMain
    set u := twoPassAlloc q l1 compMain xs need
    have h_alloc := two_pass_allocation_valid q l1 compMain xs h_nodup h_mem hsuff
    have h_shifted_exist : ∀ j ∈ shifted,
        θ ≤ (if j ∈ shifted then
              let src := torusShift (-v.1) (-v.2) j
              w.B src - (u src : ℚ) * unitCost
            else if j ∈ others then w.B j else 0) := by
      intro j hj
      rw [if_pos hj]
      rcases Finset.mem_image.mp hj with ⟨i, hi, rfl⟩
      rw [torusShift_left_inv v.1 v.2 i]
      have hu_le : (u i : ℚ) ≤ (q i : ℚ) := by exact_mod_cast h_alloc.1 i hi
      have hd_le : (u i : ℚ) * unitCost ≤ (q i : ℚ) * unitCost :=
        mul_le_mul_of_nonneg_right hu_le h_unit
      have hqb := h_q_bound i hi
      linarith
    have h_others_eq : ∀ j ∈ others,
        (if j ∈ shifted then
          let src := torusShift (-v.1) (-v.2) j
          w.B src - (u src : ℚ) * unitCost
        else if j ∈ others then w.B j else 0) = w.B j := by
      intro j hj
      have hj_not_sh : j ∉ shifted := Finset.disjoint_right.mp hdisj hj
      rw [if_neg hj_not_sh, if_pos hj]
    refine ⟨?_, ?_, h_others_eq, Or.inr ⟨rfl, h_shifted_exist⟩⟩
    · intro j hj
      dsimp only at hj ⊢
      rcases Finset.mem_union.mp hj with hjo | hjs
      · rw [h_others_eq j hjo]
        exact h_exist j (Finset.sdiff_subset hjo)
      · exact h_shifted_exist j hjs
    · intro j hj
      dsimp only at hj ⊢
      simp only [Finset.mem_union, not_or] at hj
      rw [if_neg hj.2, if_neg hj.1]
  · refine ⟨h_exist, h_zero, fun _ _ => rfl, Or.inl rfl⟩

/-- Theorem 5: `NOCTL` `(1,1,1,1,0)`, `STATIC_HOLD` `(0,0,0,0,0)`, and any control with
brake `ctl_5 = true` yield velocity `(0, 0)`, identity transition, and zero debit. -/
theorem noctl_and_brake_identity
    (w : WorldState) (compMain : Finset Site) (xs : List Site)
    (q : Site → ℕ) (unitCost : ℚ) (c : Ctl5) (portExact : Bool)
    (hc : c = ctlNOCTL ∨ c = ctlStaticHold ∨ c.ctl5 = true) :
    ctlToVel c = (0, 0) ∧
    moveStep w compMain xs q unitCost c portExact = w ∧
    (moveStep w compMain xs q unitCost c portExact).port = w.port := by
  have hvel : ctlToVel c = (0, 0) := by
    rcases hc with rfl | rfl | h5
    · rfl
    · rfl
    · simp [ctlToVel, h5]
  have hmove : moveStep w compMain xs q unitCost c portExact = w := by
    unfold moveStep
    simp [hvel, velL1]
  exact ⟨hvel, hmove, congrArg WorldState.port hmove⟩

#print axioms torus_shift_bijective
#print axioms two_pass_allocation_valid
#print axioms move_step_conserves_total_matter
#print axioms move_step_preserves_support_and_exist
#print axioms noctl_and_brake_identity

end BridgeLab.SpatialMoveConserved
