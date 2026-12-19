import JobLower
open JobExit JobLower
namespace JobDecode

-- An intentionally finite, canonical RBS subset. No arbitrary Ruby
-- names, aliases, union normalization or noncanonical layout.
def shapes : List (String × List Shape) :=
  [("nil",[.null]),("true",[.success]),
   ("nil | ::Array[::Hash[::String, ::Integer]]",[.null,.rows])]

def owners := ["::MastodonSyncListJob","::ResticJob","::WalCheckpointJob"]

def line (owner text : String) :=
  "class " ++ owner ++ "\n  def perform: [A] (*A) -> (" ++ text ++ ")\nend\n"

def readDecl (owner raw : String) : Option (List Shape) :=
  if owners.contains owner then
    (shapes.find? (fun entry => line owner entry.1 == raw)).map Prod.snd
  else none

def accepts (a : Recipe) (b : Proposal) (raw : String) :=
  agrees a b && decide (readDecl b.owner raw = some (infer b.plan))

theorem normal (ok : accepts a b raw = true) (api : Public src.api)
    (e : Eval src a.body s v t) :
    ∃ ts, readDecl b.owner raw = some ts ∧ ∃ k ∈ ts, denotes src.api v k := by
  simp only [accepts,Bool.and_eq_true,decide_eq_true_eq] at ok
  exact ⟨_,ok.2,accepted ok.1 api e⟩

def splitDecl (s : String) :=
  (s.splitOn "end\n").dropLast.map (· ++ "end\n")

def valid (recipes : List Recipe) (plans : List Proposal) (raw : String) :=
  let parts := splitDecl raw
  recipes.map Recipe.owner == owners && plans.length == owners.length &&
    parts.length == owners.length && String.join parts == raw &&
    (recipes.zip (plans.zip parts)).all fun (a,b,s) => accepts a b s

#print axioms normal
end JobDecode
open JobDecode

def main (args : List String) : IO Unit := do
  let a ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Recipe))
  let b ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := List Proposal))
  let raw ← IO.FS.readFile args[2]!
  unless valid a b raw do throw (IO.userError "decode")
  for bad in [raw ++ " ",raw ++ raw,raw.replace "true" "bool",raw.replace "nil | " "",
      raw.replace "[A]" "[B]",raw.replace "::Integer" "untyped",raw.replace "perform" "call",
      String.join (splitDecl raw).reverse] do
    if valid a b bad then throw (IO.userError "accepted mutation")
  IO.println "3 canonical declarations, 8 rejected edits"

namespace JobDecode
open JobCleanup
theorem member {a : Recipe} {b : Proposal} {src : Source (Heap Cell) Value}
    (ok : valid recipes plans raw = true)
    (mem : (a,b,decl) ∈ recipes.zip (plans.zip (splitDecl raw)))
    (api : JobState.Rules (model src containsRows))
    (cleanup : ∀ k s v t, (k = "checkpoint" ∨ k = "withShard") →
      src.cleanup k s v t → s slot = Cell.metadata ∧ Cleanup (layout slot) k s v t)
    (keys : ∀ k ∈ JobState.required b.plan, k = "checkpoint" ∨ k = "withShard")
    (e : Eval src a.body s v t) :
    ∃ ts, readDecl a.owner decl = some ts ∧
      ∃ k ∈ ts, JobState.allow (model src containsRows) t v k := by
  simp only [valid,Bool.and_eq_true] at ok
  have accept : accepts a b decl = true := List.all_eq_true.mp ok.2 (a,b,decl) mem
  simp only [accepts,Bool.and_eq_true,decide_eq_true_eq] at accept
  have identity := accept.1
  simp only [agrees,Bool.and_eq_true,beq_iff_eq] at identity
  rw [identity.1.1.1]
  exact ⟨_,accept.2,finalRows accept.1 api cleanup keys e⟩
#print axioms member
end JobDecode

namespace JobDecode
theorem covered (ok : valid recipes plans raw = true) (mem : a ∈ recipes) :
    ∃ b decl, (a,b,decl) ∈ recipes.zip (plans.zip (splitDecl raw)) := by
  simp only [valid,Bool.and_eq_true,beq_iff_eq] at ok
  have len := congrArg List.length ok.1.1.1.1
  simp only [List.length_map] at len
  have eq : recipes.length = (plans.zip (splitDecl raw)).length := by
    simp [List.length_zip,ok.1.1.1.2,ok.1.1.2,len]
  obtain ⟨i,hi,rfl⟩ := List.getElem_of_mem mem
  have h : i < (plans.zip (splitDecl raw)).length := eq ▸ hi
  let x := (plans.zip (splitDecl raw))[i]
  refine ⟨x.1,x.2,?_⟩
  have hz : i < (recipes.zip (plans.zip (splitDecl raw))).length := by rw [List.length_zip]; omega
  have hzmem := List.getElem_mem (l := recipes.zip (plans.zip (splitDecl raw))) hz
  rw [List.getElem_zip] at hzmem
  exact hzmem
#print axioms covered
end JobDecode
