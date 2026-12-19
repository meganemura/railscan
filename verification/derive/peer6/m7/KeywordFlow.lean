import Lean.Data.Json
namespace KeywordFlow
structure Edge where
  key : String
  source : List String
  fallback : Option (List String)
  target : List String
  deriving Lean.FromJson

-- The only falsy alternative in the selected nominal fragment is nil.
def infer (e : Edge) :=
  match e.fallback with
  | none => e.source
  | some alt => (e.source.filter (· != "nil")) ++ alt

def check (e : Edge) :=
  !e.source.isEmpty && !e.target.isEmpty &&
  e.source.all (fun x => x != "bool" && x != "false" && x != "untyped") &&
  e.fallback.all (fun xs => !xs.isEmpty) &&
  e.target.all (· != "untyped") &&
  (infer e).all (fun x => e.target.contains x)

inductive Eval (e : Edge) : String → Prop where
  | direct : e.fallback = none → v ∈ e.source → Eval e v
  | left : e.fallback = some alt → v ∈ e.source → v ≠ "nil" → Eval e v
  | right : e.fallback = some alt → "nil" ∈ e.source → v ∈ alt → Eval e v

theorem sound (ok : check e = true) (ev : Eval e v) : v ∈ e.target := by
  simp only [check,Bool.and_eq_true,List.all_eq_true,List.contains_iff_mem] at ok
  apply ok.2
  cases ev with
  | direct h m => simpa [infer,h] using m
  | left h m ne => simp [infer,h,m,ne]
  | right h _ m => simp [infer,h,m]

structure Call where
  keys : List String
  edges : List Edge
  owner : String
  result : String
  deriving Lean.FromJson

def accepted (c : Call) :=
  !c.keys.isEmpty && decide c.keys.Nodup && c.keys == c.edges.map Edge.key &&
    c.owner == c.result && c.edges.all check

theorem covered (ok : accepted c = true) (m : k ∈ c.keys) :
    ∃ e ∈ c.edges, e.key = k ∧ ∀ v, Eval e v → v ∈ e.target := by
  simp only [accepted,Bool.and_eq_true,List.all_eq_true,beq_iff_eq] at ok
  rw [ok.1.1.2] at m
  obtain ⟨e,inside,eq⟩ := List.mem_map.mp m
  exact ⟨e,inside,eq,fun _ h => sound (ok.2 _ inside) h⟩
#print axioms covered
end KeywordFlow
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List KeywordFlow.Call)
    | throw (IO.userError "invalid keywords")
  IO.println (toJson (rows.map KeywordFlow.accepted)).compress
