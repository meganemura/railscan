import VoteDispatch
import Lean.Data.Json
open VoteDispatch
namespace VoteReadback

-- Each keyword is absent, explicitly nil/false, or a model/true.
structure Args where
  enabled : Option Bool
  comment : Option Bool
  story : Option Bool
  deriving Lean.FromJson

def bind (a : Args) : Input :=
  ⟨a.enabled.getD true,a.comment.getD false,a.story.getD false⟩

structure Row where
  enabled : List (Option Bool)
  comment : List (Option Bool)
  story : List (Option Bool)
  result : List String
  deriving Lean.FromJson

def applies (r : Row) (a : Args) :=
  a.enabled ∈ r.enabled ∧ a.comment ∈ r.comment ∧ a.story ∈ r.story

def checkRow (r : Row) (arm : Arm) :=
  r.result == (tags arm).map spell &&
  r.enabled.all fun e => r.comment.all fun c => r.story.all fun s =>
    supports (bind ⟨e,c,s⟩) arm

theorem accepts {V S : Type} {w : Rules V S} {s t : S} {v : V} (ok : checkRow r arm = true)
    (use : applies r a) (run : Normal w (bind a) s v t) :
    ∃ k, spell k ∈ r.result ∧ w.has t v k := by
  obtain ⟨eq,guards⟩ := Bool.and_eq_true _ _ |>.mp ok
  obtain ⟨he,hc,hs⟩ := use
  have h := List.all_eq_true.mp (List.all_eq_true.mp (List.all_eq_true.mp guards _ he) _ hc) _ hs
  obtain ⟨k,m,b⟩ := VoteDispatch.sound (i := bind a) h run
  rw [beq_iff_eq.mp eq]
  exact ⟨k,List.mem_map.mpr ⟨k,m,rfl⟩,b⟩

def arms := [Arm.off,.comment,.story,.commentAlone,.fallback]
def domain := [none,some false,some true]

def check (rows : List Row) :=
  rows.length == arms.length &&
  (rows.zip arms).all (fun pair => checkRow pair.1 pair.2) &&
  rows.any (fun r => r.enabled == domain && r.comment == domain && r.story == domain)

theorem covers (ok : check rows = true) (a : Args) : ∃ r ∈ rows, applies r a := by
  obtain ⟨r,mem,h⟩ := List.any_eq_true.mp ((Bool.and_eq_true _ _).mp ok).2
  simp only [Bool.and_eq_true,beq_iff_eq] at h
  have full (x : Option Bool) : x ∈ domain := by cases x with
    | none => simp [domain]
    | some b => cases b <;> simp [domain]
  exact ⟨r,mem,by simp [applies,h.1.1,h.1.2,h.2,full]⟩
theorem linked (ok : check rows = true) (member : r ∈ rows) :
    ∃ arm, checkRow r arm = true := by
  have h := (Bool.and_eq_true _ _).mp ((Bool.and_eq_true _ _).mp ok).1
  have len := beq_iff_eq.mp h.1
  have m : r ∈ (rows.zip arms).map Prod.fst := by
    rw [List.map_fst_zip]
    · exact member
    · omega
  obtain ⟨⟨x,y⟩,mem,rfl⟩ := List.mem_map.mp m
  exact ⟨y,List.all_eq_true.mp h.2 _ mem⟩

theorem everyApplicable {V S : Type} {w : Rules V S} {s t : S} {v : V}
    (ok : check rows = true) (member : r ∈ rows) (use : applies r a)
    (run : Normal w (bind a) s v t) : ∃ k, spell k ∈ r.result ∧ w.has t v k := by
  obtain ⟨arm,h⟩ := linked ok member
  exact accepts h use run
#print axioms everyApplicable
#print axioms covers
#print axioms accepts
end VoteReadback

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson? (α := List (List VoteReadback.Row)))
  IO.println (Lean.toJson (rows.map VoteReadback.check)).compress
