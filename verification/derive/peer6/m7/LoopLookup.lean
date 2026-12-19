import NormalUnion
import Lean
namespace LoopLookup
open NormalUnion
inductive Tag where
  | cls | mod | nil | other
  deriving DecidableEq
structure Site where
  owner : String
  name : String
  guard : String
  raises : Bool
  deriving Lean.FromJson

def passes (g : String) (v : Tag) :=
  (g = "Class" ∧ v = .cls) ∨ (g = "Module" ∧ v = .mod)

def allowed (r : Site) (v : Tag) :=
  passes r.guard v ∨ (r.raises = false ∧ v = .nil)

variable {S : Type}
structure Lookup (S : Type) where
  done : S → Prop
  retry : S → S → Prop
  resolve : S → Tag → Prop
  accepts : S → Tag → Prop
  cleanup : S → Prop

def asLoop (k : Lookup S) : Loop S Tag :=
  ⟨k.done,k.retry,fun s v => k.resolve s v ∧ k.accepts s v ∧ k.cleanup s,.nil⟩

def normal (r : Site) (k : Lookup S) (start : S) (v : Tag) :=
  Result (asLoop k) start v ∧ (r.raises = true → v ≠ .nil)

theorem bound {r : Site} {k : Lookup S} (guard : ∀ s v, k.accepts s v → passes r.guard v)
    (run : normal r k start v) : allowed r v := by
  obtain ⟨res,post⟩ := run
  cases res with
  | done => exact .inr ⟨by cases h : r.raises <;> simp_all [asLoop],rfl⟩
  | brk _ payload => exact .inl (guard _ _ payload.2.1)

def emit (r : Site) : Option String :=
  if r.guard == "Class" || r.guard == "Module" then
    some ("::" ++ r.guard ++ if r.raises then "" else "?")
  else none

def denotes (ty : String) (v : Tag) :=
  (ty = "::Class" ∧ v = .cls) ∨
  (ty = "::Module" ∧ (v = .mod ∨ v = .cls)) ∨
  (ty = "::Class?" ∧ (v = .cls ∨ v = .nil)) ∨
  (ty = "::Module?" ∧ (v = .mod ∨ v = .cls ∨ v = .nil))

theorem generated {r : Site} {k : Lookup S}
    (guard : ∀ s v, k.accepts s v → passes r.guard v)
    (run : normal r k start v) (ok : emit r = some ty) : denotes ty v := by
  have h := bound guard run
  unfold emit at ok
  cases eq : r.raises <;> simp [eq] at ok <;>
    rcases ok with ⟨g|g,rfl⟩ <;> simp [allowed,passes,eq,g] at h <;> simp [denotes,g] <;> grind

#print axioms generated
end LoopLookup

open LoopLookup
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let sites ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "lookup.json")) >>= Lean.fromJson? (α := List Site))
  unless sites.length == 5 do throw (IO.userError "inventory")
  let mut text := ""
  for r in sites do
    let some ty := emit r | throw (IO.userError "unresolved guard")
    if (emit {r with guard := "unknown"}).isSome then throw (IO.userError "open")
    text := text ++ s!"module {r.owner}\n  def {r.name}: (::String) -> {ty}\nend\n"
  IO.FS.writeFile (dir ++ "lookup.rbs") text

namespace LoopLookup
def isClass : Tag → Bool
  | .cls => true
  | _ => false

def isModule : Tag → Bool
  | .cls | .mod => true
  | _ => false

def test (g : String) (v : Tag) (subclass : Bool) :=
  if g == "Class" then isClass v && subclass
  else if g == "Module" then isModule v && !isClass v
  else false

theorem refineGuard (h : test g v extra = true) : passes g v := by
  unfold test at h
  split at h
  · cases v <;> simp_all [isClass,passes]
  · split at h
    · cases v <;> simp_all [isClass,isModule,passes]
    · contradiction

def filtered (k : Lookup S) (r : Site) (extra : S → Tag → Bool) : Lookup S :=
  { k with accepts := fun s v => test r.guard v (extra s v) = true }

theorem selected {r : Site} {k : Lookup S}
    (run : normal r (filtered k r extra) start v) (ok : emit r = some ty) :
    denotes ty v :=
  generated (fun _ _ h => refineGuard h) run ok

#print axioms selected
end LoopLookup
