import Poly
namespace PolyCache
variable {V : Type}
inductive Op (V : Type) where
  | get | reload | put (arg : Option V)

def fits (base : V → Prop) (v : Option V) := ∀ x, v = some x → base x
inductive Step (base : V → Prop) : Option V → Op V → Option V → Option V → Prop
  | cached : Step base old .get old old
  | fetched : fits base v → Step base old .get v v
  | reload : fits base v → Step base old .reload v v
  | put : fits base v → Step base old (.put v) v v

theorem generic {base : V → Prop} (pre : fits base old) (r : Step base old op value post) :
    fits base value ∧ fits base post ∧
    (∀ arg, op = .put arg → ∀ P : Option V → Prop, P arg → P value) := by
  cases r <;> simp_all

theorem setter {base : V → Prop} (r : Step base old (.put a) out post) :
    out = a ∧ post = a ∧ fits base post := by
  cases r <;> simp_all

theorem reload {base : V → Prop} (r : Step base old .reload out post) :
    fits base out ∧ fits base post := by
  cases r <;> simp_all

#print axioms setter
#print axioms reload

-- Without a target whitelist the least common read predicate must
-- include every allowed transient assignment, even before validation.
theorem necessary {Q : Option V → Prop} {base : V → Prop} (h : ∀ v, fits base v → ∀ out post, Step base v .get out post → Q out) :
    ∀ v, fits base v → Q v := fun v hv => h v hv _ _ .cached

structure Evidence where
  writer : Bool
  cache : Bool
  load : Bool

def rows (e : Evidence) (n : String) :=
  let setter := if e.writer then
    s!"  def {n}=: [A < (::ActiveRecord::Base | nil)] (A) -> A\n" else ""
  let get := if e.cache && e.load then s!"  def {n}: () -> ::ActiveRecord::Base?\n" else ""
  let reload := if e.load then s!"  def reload_{n}: () -> ::ActiveRecord::Base?\n" else ""
  setter ++ get ++ reload

#print axioms generic
#print axioms necessary
end PolyCache
open PolyCache
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "poly.json")) >>= Lean.fromJson? (α := List Poly.Row))
  for writer in [false,true] do
    for cache in [false,true] do
      for db in [false,true] do
        let mut raw := "class ::ActiveRecord::Base\nend\n"
        for f in fs do
          unless (Poly.emit f).isSome do throw (IO.userError f.name)
          raw := raw ++ s!"class ::{f.owner}\n" ++ rows ⟨writer,cache,db⟩ f.name ++ "end\n"
        IO.FS.writeFile (dir ++ s!"poly-{writer}-{cache}-{db}.rbs") raw
