import Lean.Data.Json
open Lean
namespace SitePartition
structure Entry where
  site : String
  deps : List String
  deriving FromJson
structure Audit where
  inventory : List String
  entries : List Entry
  missing : List String
  deriving FromJson

def slots (a : Audit) := a.entries.map Entry.site ++ a.missing

def check (a : Audit) :=
  decide a.inventory.Nodup && decide (slots a).Nodup &&
  a.inventory.all (fun s => (slots a).contains s) &&
  (slots a).all (fun s => a.inventory.contains s) &&
  a.entries.all (fun e => !e.deps.isEmpty)

theorem exactCover (ok : check a = true) : ∀ s, s ∈ slots a ↔ s ∈ a.inventory := by
  simp only [check,Bool.and_eq_true,decide_eq_true_eq,List.all_eq_true,
    List.contains_iff_mem] at ok
  exact fun s => ⟨ok.1.2 s,ok.1.1.2 s⟩

def kept (a : Audit) (cut : List String) :=
  a.entries.filter fun e => !(e.deps.any cut.contains)

theorem survives : e ∈ kept a cut ↔ e ∈ a.entries ∧ ∀ d ∈ e.deps, d ∉ cut := by
  simp [kept,List.any_eq_false]

theorem unique (ok : check a = true) (mem : e ∈ kept a cut) :
    e.site ∈ a.inventory ∧ e.site ∉ a.missing := by
  have h := List.mem_map_of_mem (f := Entry.site) (survives.mp mem).1
  have hs : e.site ∈ slots a := List.mem_append_left _ h
  refine ⟨(exactCover ok _).mp hs,?_⟩
  simp only [check,Bool.and_eq_true,decide_eq_true_eq] at ok
  exact fun hm => (List.nodup_append.mp ok.1.1.1.2).2.2 _ h _ hm rfl
#print axioms unique
end SitePartition

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List SitePartition.Audit)
    | throw (IO.userError "bad inventory")
  IO.println (toJson (rows.map SitePartition.check)).compress
