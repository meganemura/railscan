import Lean.Data.Json
namespace JsonFields

structure Write where
  key : String
  types : List String
  optional : Bool
deriving Lean.FromJson, Lean.ToJson

-- A trace has the last assignment first. A missing optional assignment
-- preserves the old field, including absence.
inductive Lookup (key : String) : List Write → Option String → Prop where
  | absent : Lookup key [] none
  | here : w.key = key → t ∈ w.types → Lookup key (w :: ws) (some t)
  | earlier : (w.key ≠ key ∨ w.optional = true) → Lookup key ws v →
      Lookup key (w :: ws) v

structure Bound where
  types : List String
  optional : Bool
deriving Lean.ToJson, Lean.FromJson, DecidableEq

def infer (key : String) : List Write → Bound
  | [] => ⟨[],true⟩
  | w :: ws =>
    if w.key = key then
      if w.optional then
        ⟨(w.types ++ (infer key ws).types).eraseDups,(infer key ws).optional⟩
      else ⟨w.types,false⟩
    else infer key ws

def covers (b : Bound) : Option String → Prop
  | none => b.optional = true
  | some t => t ∈ b.types

theorem sound (h : Lookup k ws v) : covers (infer k ws) v := by
  induction h with
  | absent => rfl
  | here eq mem => simp [infer,eq,covers]; split <;> simp [mem]
  | earlier cond _ ih =>
    rw [infer]
    split
    · rename_i eq
      have opt := cond.resolve_left (fun ne => ne eq)
      simp [opt]
      cases ‹Option String› <;> simp_all [covers]
    · exact ih

theorem written (h : Lookup k ws (some t)) : k ∈ ws.map Write.key := by
  generalize hv : some t = v at h
  induction h with
  | absent => cases hv
  | here eq _ => simp [eq]
  | earlier _ _ ih => simp [ih hv]

def fields (ws : List Write) :=
  (ws.map Write.key).eraseDups.map fun k => (k,infer k ws.reverse)

theorem field (h : Lookup k ws.reverse (some t)) :
    ∃ b, (k,b) ∈ fields ws ∧ t ∈ b.types := by
  have key := written h
  exact ⟨_,List.mem_map.mpr ⟨k,by simpa using key,rfl⟩,sound h⟩
structure Output where
  fields : List (String × Bound)
  keys : List String
  values : List String
deriving Lean.FromJson

def keyType (k : String) := if k.startsWith "str:" then "::String" else "::Symbol"

def accepts (ws : List Write) (o : Output) : Bool :=
  let fs := fields ws
  if fs.any (fun f => f.1.startsWith "str:") then
    decide (o.fields = [] ∧ o.keys = (fs.map (fun f => keyType f.1)).eraseDups ∧
      o.values = (fs.flatMap (fun f => f.2.types)).eraseDups)
  else decide (o.keys = [] ∧ o.values = [] ∧ o.fields = fs)

theorem decoded (ok : accepts ws o = true) (h : Lookup k ws.reverse (some t)) :
    (keyType k ∈ o.keys ∧ t ∈ o.values) ∨
    ∃ b, (k,b) ∈ o.fields ∧ t ∈ b.types := by
  obtain ⟨b,mem,ty⟩ := field h
  unfold accepts at ok
  dsimp only at ok
  split at ok
  · have eq := of_decide_eq_true ok
    left
    rw [eq.2.1,eq.2.2,List.mem_eraseDups,List.mem_eraseDups]
    exact ⟨List.mem_map.mpr ⟨_,mem,rfl⟩,List.mem_flatMap.mpr ⟨_,mem,ty⟩⟩
  · have eq := of_decide_eq_true ok
    right
    rw [eq.2.2]
    exact ⟨b,mem,ty⟩
end JsonFields
#print axioms JsonFields.decoded
#print axioms JsonFields.field
#print axioms JsonFields.sound
open Lean JsonFields
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let .ok rows := Json.parse raw >>= fromJson? (α := List (List Write))
    | throw (IO.userError "bad IR")
  unless rows.all (fun ws => !ws.isEmpty && ws.all (fun w => !w.types.isEmpty)) do
    throw (IO.userError "empty type set")
  if let some (file : String) := args[1]? then
    let json ← IO.FS.readFile file
    let .ok checks := Json.parse json >>= fromJson? (α := List (List Output))
      | throw (IO.userError "bad outputs")
    for outputs in checks do
      IO.println (toJson (rows.length == outputs.length &&
        (rows.zip outputs).all (fun (ws,o) => accepts ws o))).compress
  else IO.println (toJson (rows.map fields)).compress
