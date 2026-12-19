import Simple
open Body
namespace Stage
structure Row where
  line : Nat
  cert : Param.Certificate
  ty : String
  deriving Lean.FromJson

def decode (ty : String) (v : V) : Prop :=
  (ty = "bool" ∧ ∃ b, v = .bool b) ∨
  (ty = "::Integer" ∧ ∃ n, v = .num n) ∨
  (ty = "::String" ∧ ∃ x, v = .str x) ∨
  (ty = "::String | nil" ∧ Param.fits v)

def check (r : Row) :=
  Simple.accepts r.cert &&
  (r.cert.signature == "() -> " ++ r.ty || r.cert.signature == "() -> (" ++ r.ty ++ ")") &&
  ["bool","::String","::Integer","::String | nil"].contains r.ty

theorem bound (r : Row) (ok : check r = true)
    (api : Simple.needs w s r.cert)
    (run : Allows w fuel r.cert.ir s (.normal v) post) :
    decode r.ty v ∧ post.locals = s.locals := by
  simp [check] at ok
  obtain ⟨⟨acc,link⟩,ty⟩ := ok
  obtain ⟨val,stable⟩ := Simple.linked acc api run
  refine ⟨?_,stable⟩
  rcases ty with h | h | h | h <;> rcases link with e | e <;>
    simp [Simple.denotes,decode,e,h] at val ⊢ <;> exact val
#print axioms bound
end Stage

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Stage.Row))
  unless rows.map (·.line) == [99,259,698,725,805,1222,1255,1278] &&
    rows.all Stage.check do throw (IO.userError "stage mismatch")
  for r in rows do
    if Stage.check {r with ty := "untyped"} ||
       Stage.check {r with ty := if r.ty == "bool" then "::String" else "bool"} then
      throw (IO.userError "wrong type accepted")
  IO.println "8 conditional inclusions, 16 controls rejected"
