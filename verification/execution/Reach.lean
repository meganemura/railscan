import Body
open Body Lean
namespace Reach

structure Check where
  -- A missing check is not a successful check.
  typed : Bool
  subtype : Bool
  deriving FromJson

structure Evidence where
  initialized : Bool
  firstTyped : Bool
  complete : Bool
  clean : Bool
  sites : List Check
  deriving FromJson

def accept (e : Evidence) : Bool :=
  e.initialized && e.firstTyped && e.complete && e.clean &&
    e.sites.all (fun c => c.typed && c.subtype)

structure Event where
  site : Nat
  value : V

def replay (key : String) (m : Body.Map) (events : List Event) :=
  events.foldl (fun acc a => write acc key a.value) m

-- Site coverage and soundness of the checker are external obligations.
theorem preserved (e : Evidence) (key : String) (first : V → Prop)
    (rhs : Nat → V → Prop) (m : Body.Map) (events : List Event)
    (gate : accept e = true)
    (init : first (Body.read m key))
    (covers : ∀ a ∈ events, ∃ c, e.sites[a.site]? = some c)
    (typed : ∀ a ∈ events, ∀ c, e.sites[a.site]? = some c →
      c.typed = true → rhs a.site a.value)
    (sub : ∀ (i : Nat) c, e.sites[i]? = some c → c.subtype = true →
      ∀ v, rhs i v → first v) :
    first (Body.read (replay key m events) key) := by
  have ok := (Bool.and_eq_true_iff.mp gate).2
  induction events generalizing m with
  | nil => exact init
  | cons a tail ih =>
    obtain ⟨c,h⟩ := covers a (by simp)
    have flags := Bool.and_eq_true_iff.mp (List.all_eq_true.mp ok c (List.mem_of_getElem? h))
    apply ih (write m key a.value)
    · simp [Body.read,write]
      exact sub a.site c h flags.2 a.value (typed a (by simp) c h flags.1)
    · exact fun x hx => covers x (List.mem_cons_of_mem _ hx)
    · exact fun x hx => typed x (List.mem_cons_of_mem _ hx)

theorem refuseUntyped (e : Evidence) (c : Check) (mem : c ∈ e.sites)
    (bad : c.typed = false) : accept e = false := by
  cases h : accept e with
  | false => rfl
  | true =>
    have ok := List.all_eq_true.mp (Bool.and_eq_true_iff.mp h).2 c mem
    simp [bad] at ok
end Reach
#print axioms Reach.preserved
#print axioms Reach.refuseUntyped
