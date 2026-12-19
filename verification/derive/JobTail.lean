import Lean.Data.Json
namespace JobTail
-- Successful find_or_create_by! gives a record. A handled uniqueness
-- violation returns nil. All other exceptions have no normal result here.
inductive Row (α : Type)
| created (a : α)
| rescued

def kept {α} : Row α → Option α
| .created x => some x
| .rescued => none

theorem filterBound {α} (P : α → Prop) (rows : List (Row α))
    (ok : ∀ x, .created x ∈ rows → P x) :
    ∀ x ∈ rows.filterMap kept, P x := by
  intro x hx
  obtain ⟨r,hr,h⟩ := List.mem_filterMap.mp hx
  cases r with
  | rescued => contradiction
  | created v =>
    simp [kept] at h
    exact h ▸ ok v hr

inductive Exit (α : Type)
| raised
| returned (x : α)

def guard {α} (skip : Bool) (e : Exit α) : Exit (Option α) :=
  if skip then .returned none else
    match e with
    | .raised => .raised
    | .returned a => .returned (some a)

theorem guardBound {α} (P : α → Prop) (skip : Bool) (e : Exit α)
    (ok : ∀ x, e = .returned x → P x) {v}
    (h : guard skip e = .returned (some v)) : P v := by
  cases skip <;> cases e <;> simp [guard] at h
  exact ok v (by simp [h])

-- Caller argument slots already checked upstream. The two branches can
-- be withdrawn independently. The save! result uses the Rails API rule.
structure Flow where
  syncArg : String
  eventArg : String
  selfArg : String
  record : String
  syncSlots : List Nat
  eventSlots : List Nat
  deriving Lean.FromJson

def plans (f : Flow) : List (List String × List (Nat × String)) :=
  let sync := ["sync_input","closed_sync","single_target","find_or_initialize","save_bang"]
  let mod := ["hotspot_input","closed_notice","single_target","moderators",
    "find_or_create_bang","unique_rescue","filter_map","comment_batch"]
  let arr := "::Array[" ++ f.record ++ "]"
  let opt := arr ++ "?"
  let union := f.eventArg ++ " | " ++ f.selfArg
  let bang := "true"
  [(sync,f.syncSlots.zip [f.syncArg,bang,bang]),
   (mod,f.eventSlots.zip [f.selfArg,opt,f.eventArg,opt,f.eventArg,opt,
      union,"::String",arr,opt])]

def propose (f : Flow) (cut : List String) :=
  (plans f).flatMap fun (ds,slots) => if ds.all (fun d => !cut.contains d) then slots else []

theorem supported {f cut s} (h : s ∈ propose f cut) :
    ∃ p ∈ plans f, s ∈ p.2 ∧ ∀ d ∈ p.1, d ∉ cut := by
  obtain ⟨⟨ds,slots⟩,hp,h⟩ := List.mem_flatMap.mp h
  refine ⟨(ds,slots),hp,?_⟩
  change s ∈ (if ds.all (fun d => !cut.contains d) then slots else []) at h
  split at h
  · rename_i e
    exact ⟨h,by simpa using e⟩
  · contradiction
#print axioms filterBound
#print axioms guardBound
#print axioms supported
end JobTail
open JobTail Lean
def main (args : List String) : IO Unit := do
  let file :: cut := args | throw (IO.userError "flow")
  let f ← IO.ofExcept (fromJson? (α := Flow) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  unless (!f.syncArg.isEmpty || cut.contains "sync_input") && (!f.eventArg.isEmpty || cut.contains "hotspot_input") &&
      !f.selfArg.isEmpty && !f.record.isEmpty do
    throw (IO.userError "missing premise")
  unless f.syncSlots.length == 3 && f.eventSlots.length == 10 &&
      decide (f.syncSlots ++ f.eventSlots).Nodup do
    throw (IO.userError "invalid cohort")
  IO.println (toJson (plans f,propose f cut)).compress
