import Lean.Data.Json
namespace NameClosure
structure Provider where
  name : String
  deps : List String
  origin : String
  deriving Lean.FromJson

def extend (cut known : List String) (p : Provider) : List String :=
  if !cut.contains p.origin && p.deps.all known.contains then p.name :: known else known

def names (cut : List String) (ps : List Provider) :=
  ps.foldr (fun p known => extend cut known p) []

theorem live {cut known : List String} {p : Provider}
    (ok : (!cut.contains p.origin && p.deps.all known.contains) = true) :
    p.origin ∉ cut ∧ ∀ d ∈ p.deps, d ∈ known := by simpa using ok

theorem supported {cut ps n} (h : n ∈ names cut ps) :
    ∃ p ∈ ps, p.name = n ∧ p.origin ∉ cut ∧ ∀ d ∈ p.deps, d ∈ names cut ps := by
  unfold names at *
  induction ps with
  | nil => simp at h
  | cons p xs ih =>
    simp only [List.foldr_cons,extend] at h ⊢
    split at h
    · rename_i ok
      simp only [ok,ite_true]
      have ok := live ok
      rcases List.mem_cons.mp h with eq | seen
      · exact ⟨p,by simp,eq.symm,ok.1,fun d hd => List.mem_cons_of_mem _ (ok.2 d hd)⟩
      · obtain ⟨q,hq,he,ho,hd⟩ := ih seen
        exact ⟨q,List.mem_cons_of_mem _ hq,he,ho,fun d hq' => List.mem_cons_of_mem _ (hd d hq')⟩
    · rename_i no
      simp only [no]
      obtain ⟨q,hq,he,ho,hd⟩ := ih h
      exact ⟨q,List.mem_cons_of_mem _ hq,he,ho,hd⟩
#print axioms supported
end NameClosure
open Lean NameClosure
def main (args : List String) : IO Unit := do
  let file :: cut := args | throw (IO.userError "providers")
  let ps ← IO.ofExcept (fromJson? (α := List Provider) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  unless decide (ps.map Provider.name).Nodup do throw (IO.userError "duplicate name")
  IO.println (toJson (names cut ps)).compress
