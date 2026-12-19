import JsonInit
namespace FactoryRbs
open Body Terminal Correlated JsonLife JsonFrame
structure Evidence where
  owner : String
  name : String
  code : String
  site : String
  msg : String
  factory : String
  ctor : String
  initializer : String
  serial : String
  deriving Lean.FromJson

def arguments := "(::Symbol code, ?::String description) ?{ (?) -> untyped } -> "
def record := "{ error: ::String, ?error_description: ::String }"
def check (e : Evidence) :=
  e.owner == "::Oauth::Error" && e.name == e.code &&
  e.factory == "(?::String? description) ?{ (?) -> untyped } -> " ++ e.owner &&
  e.ctor == arguments ++ e.owner && e.initializer == arguments ++ "void" &&
  e.serial == "[A] (*A) ?{ (?) -> untyped } -> " ++ record

def accepts (ty : String) (v : Val) := ty = record ∧ Bound v

theorem linked {w fuel s v t k u e}
    (h : check e = true)
    (input : IsText (Body.read s.locals "description") ∨ Body.read s.locals "description" = .null)
    (ok : Allows w fuel (Factory.make e.site e.code "description" e.msg) s (.normal v) t)
    (classOf : V → String)
    (standard : ∀ text, (invoke w e.site w.self [.sym e.code,.str text]).run s = (.ok v,t) →
      classOf v = e.owner ∧ Nonempty (JsonInit.Construction k e.code text t.heap))
    (after : Later k t.heap u) (args : List Val) (r : Val)
    (normal : RestFrame.Run JsonFrame.Step Done args (start k u) r) :
    (∃ text, (invoke w e.site w.self [.sym e.name,.str text]).run s = (.ok v,t)) ∧
    e.ctor = arguments ++ classOf v ∧
    e.serial = "[A] (*A) ?{ (?) -> untyped } -> " ++ record ∧
    (∃ d, r = .record (.str e.name) (some (.str d))) ∧ accepts record r := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at h
  obtain ⟨⟨⟨⟨⟨_,name⟩,_⟩,ctor⟩,_⟩,serial⟩ := h
  obtain ⟨text,sent⟩ := Factory.sent input ok
  have cl := (standard text sent).1
  obtain ⟨d,value,bound⟩ := JsonInit.result input ok (fun x hx => (standard x hx).2) after args r normal
  rw [name,cl]
  exact ⟨⟨text,sent⟩,ctor,serial,⟨d,value⟩,rfl,bound⟩
#print axioms linked
end FactoryRbs
open Lean
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List FactoryRbs.Evidence)
    | throw (IO.userError "bad evidence")
  IO.println (toJson (rows.map FactoryRbs.check)).compress
