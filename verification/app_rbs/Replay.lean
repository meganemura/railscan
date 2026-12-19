import Certificate
namespace AppRBS

-- Exact RBS fragment emitted by the strategy overlay. No assertion
-- about arbitrary RBS, overload priority, or wildcard trait safety.
def render (name model : String) (traits block : Bool) :=
  "(:" ++ name ++ (if traits then ", *untyped" else "") ++ ", **untyped)" ++
  (if block then " ?{ (untyped) -> untyped }" else "") ++ " -> " ++ model

def narrow (name model : String) (trait : Option String) :=
  "(:" ++ name ++ (trait.map (", :" ++ ·)).getD "" ++ ", **untyped) -> " ++ model

def fragment (raw name : String) (traits block : Bool) (f : Factory) (init : Bool) :=
  !traits && raw == render name f.model traits block &&
  agrees f.model (if block then [create f init, create {f with keyEffects := [.unknown]} init]
    else [create f init])

theorem noWildcard (raw name : String) (traits : Bool) (f : Factory) (init : Bool) :
    fragment raw name traits true f init = false := by
  simp [fragment, arbitraryBlock, agrees]

theorem literal {raw name traits f init} (ok : fragment raw name traits false f init = true) :
    raw = render name f.model traits false ∧ create f init = some f.model := by
  simp [fragment,agrees] at ok
  exact ⟨ok.1.2,ok.2⟩

-- Two-slot certificate for a call result and its use. Additional
-- origins (including unknown alternatives) cannot silently disappear.
def seeds (xs : List (Option String)) (i : Bool) (v : Option String) :=
  i = false ∧ v ∈ xs
def edge (i j : Bool) := i = true ∧ j = false

theorem slot (xs : List (Option String)) (m : String) (ok : agrees m xs = true) :
    ∀ v, FormalOrigins.Reaches (seeds xs) edge true v ↔ v = some m := by
  have cert : FormalOrigins.Check (seeds xs) edge (fun _ => True)
      (fun _ v => v ∈ xs) (fun i _ => if i then 1 else 0) := by
    refine ⟨by simp, fun _ _ _ h => h.2, fun _ _ _ _ _ h => h, ?_⟩
    intro i v _ mem
    cases i
    · exact .inl ⟨rfl,mem⟩
    · exact .inr ⟨false,⟨rfl,rfl⟩,mem,by decide⟩
  exact origins (xs := fun _ => xs) cert trivial ok

def complete : Scope := ⟨some "fixture",true,true,true,true,true⟩
def observed : Scope := ⟨none,false,false,false,false,false⟩

def holes := [observed,{complete with generation := some "stale"},
  {complete with environment := false},{complete with producer := false},
  {complete with history := false},{complete with coverage := false},
  {complete with lexical := false}]

example : holes.all (fun s => !closed "fixture" s) = true := by decide +kernel

def base : Factory := ⟨"::Domain", true,true,true,true,true,[.keep],[.keep]⟩
def alternatives := [{base with stockStrategy := false}, {base with defaultCtor := false},
  {base with stockNew := false}, {base with traitsResolved := false},
  {base with saveBang := false}, {base with suffix := [.invalidate]},
  {base with keyEffects := [.invalidate]}, {base with suffix := [.unknown]}]
example : alternatives.all (fun f => (create f true).isNone) = true ∧
    create base false = none ∧ agrees base.model [create base true,none] = false := by decide +kernel

def src := "find_or_create_origin"
def dst := "resolve_origin_probe"
def testSite (s : Flow.Site) (scope : Scope) :=
  edit "fixture" complete scope base.model [create base true] 1 src dst (n := 1) (fun _ => s)

#print axioms noWildcard
#print axioms literal
#print axioms slot
end AppRBS
