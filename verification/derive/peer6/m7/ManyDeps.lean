import AssocDeps
import AssocMany
namespace ManyDeps
open AssocDeps AssocMany
variable {base extra : List Rule}

-- Adding new heads cannot create new proofs for the old index range
-- when every old dependency already belongs to that range.
theorem conservative
    (bounded : ∀ r ∈ base, ∀ j ∈ r.refs, j < limit)
    (fresh : ∀ r ∈ extra, limit ≤ r.head) (old : i < limit) :
    Derives (base ++ extra) live i ↔ Derives base live i := by
  constructor
  · intro d
    induction d with
    | step r mem ok links ih =>
      rcases List.mem_append.mp mem with m | m
      · exact .step r m ok (fun j h => ih j h (bounded r m j h))
      · exact False.elim (Nat.not_lt.mpr (fresh r m) old)
  · exact transport (fun r m => List.mem_append_left _ m)

def effects : Method → List String
  | .read => []
  | .ids => ["idsClean"]
  | .write | .writeIds => ["recordsClean"]

def rule (i : Nat) (site : String) (m : Method) : Rule :=
  ⟨i,["binding:" ++ site,"local:" ++ toString i] ++ effects m ++
    (effects m).map (fun s => s ++ ":" ++ site),[]⟩

def facts (live : String → Bool) (site : String) : Proof :=
  ⟨live "idsClean" && live ("idsClean:" ++ site),
   live "recordsClean" && live ("recordsClean:" ++ site)⟩

theorem admitted (ok : active live (rule i site m) = true)
    (r : Run target (facts live site) m out) : valid target m out := by
  apply (criterion _ _ _).mp _ _ r
  cases m <;> simp_all [active,rule,effects,enabled,facts]

theorem outcome (unique : ∀ r ∈ rs, r.head = i → r = rule i site m)
    (member : Derives rs live i) (run : Run target (facts live site) m out) :
    valid target m out := by
  cases member with
  | step r mem ok _ =>
    have eq := unique r mem rfl
    rw [eq] at ok
    exact admitted ok run
#print axioms conservative
#print axioms outcome
end ManyDeps
open ManyDeps AssocDeps AssocMany
def collectionRules (base : List Rule) (direct : List Fact) (other : List ExtraProxy.Entry) : IO (List Rule) := do
  unless base.length == 783 && base.all (fun r => r.head < 782 && r.refs.all (· < 782)) &&
      direct.length == 39 && other.length == 26 do throw (IO.userError "inventory")
  let mut added := #[]
  for f in direct do
    unless (emit ⟨true,true⟩ f).isSome do throw (IO.userError "owner")
    for m in [Method.read,.write,.ids,.writeIds] do
      added := added.push (rule (782 + added.size) (f.owner ++ "#" ++ f.name) m)
  for f in other do
    unless (ExtraProxy.emit f).isSome do throw (IO.userError "proxy")
    added := added.push (rule (782 + added.size) (f.owner ++ "#" ++ f.name) .read)
  return base ++ added.toList

def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let base ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "assoc_rules.json")) >>= Lean.fromJson? (α := List Rule))
  let direct ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "many.json")) >>= Lean.fromJson? (α := List Fact))
  let other ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "many_proxy.json")) >>= Lean.fromJson? (α := List ExtraProxy.Entry))
  let rs ← collectionRules base direct other
  let cases ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "many_tests.json")) >>= Lean.fromJson? (α := List (List String × List Nat)))
  let mut out := #[]
  for (cut,lost) in cases do
    let live := fun k => !cut.contains k
    let some ks := replay rs live | throw (IO.userError "order")
    let absent := (List.range 964).filter (fun i => !ks.contains i)
    unless absent == lost && ks.length + lost.length == 964 do throw (IO.userError s!"mismatch {cut}")
    out := out.push absent
  IO.FS.writeFile (dir ++ "many_lost.json") (Lean.toJson out).compress
  IO.println s!"{cases.length} combined closures"
