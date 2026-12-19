import ValueCoverage
namespace ReaderOutput
open ValueCoverage LbReaders

structure Decl where
  owner : String
  name : String
  tags : List String
  deriving Lean.FromJson, DecidableEq

def renderRows (rows : List Decl) : String :=
  String.join ((rows.map Decl.owner).eraseDups.map fun owner =>
    let group := rows.filter (·.owner == owner)
    "class " ++ owner ++ "\n" ++ String.join (group.map fun d =>
      "  def " ++ d.name ++ ": () -> (" ++ String.intercalate " | " d.tags ++ ")\n") ++ "end\n")

def env : ReaderBypass.Entry := ⟨false,true,false⟩
def project (slots : Slots) (fs : List Field) : List Decl :=
  fs.filterMap fun f => (derive true slots env f).map fun ts => ⟨f.owner,f.name,ts⟩

def valid (slots : Slots) (fs : List Field) (rows : List Decl) (raw : String) : Bool :=
  decide (rows = project slots fs) && raw == renderRows rows &&
  decide (rows.map fun d => (d.owner,d.name)).Nodup

theorem output (ok : valid slots fs rows raw = true)
    (mem : f ∈ fs) (issued : derive true slots env f = some ts)
    (run : Run slots env f xs v) :
    raw = renderRows rows ∧ Decl.mk f.owner f.name ts ∈ rows ∧
    ∀ u ∈ v :: xs, tag u ∈ ts := by
  simp [valid] at ok
  refine ⟨ok.1.2, ?_, allValues issued run⟩
  rw [ok.1.1]
  exact List.mem_filterMap.mpr ⟨f,mem,by simp [issued]⟩
#print axioms output

theorem provenance (ok : valid slots fs rows raw = true) (member : d ∈ rows) :
    ∃ f ∈ fs, f.owner = d.owner ∧ f.name = d.name ∧
      derive true slots env f = some d.tags ∧
      (covered slots f = true → ∃ v, Run slots env f [] v) ∧
      ∀ xs v, Run slots env f xs v → ∀ u ∈ v :: xs, tag u ∈ d.tags := by
  simp [valid] at ok
  rw [ok.1.1] at member
  obtain ⟨f,mem,h⟩ := List.mem_filterMap.mp member
  cases issued : derive true slots env f with
  | none => simp [issued] at h
  | some ts =>
    simp [issued] at h
    subst d
    exact ⟨f,mem,rfl,rfl,issued,fun yes => ValueCoverage.nonempty yes env,
      fun _ _ run => allValues issued run⟩
#print axioms provenance
end ReaderOutput
open ReaderOutput LbReaders
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fields ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "parser.json")) >>= Lean.fromJson? (α := List Field))
  for i in [:21] do
    let slots ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ s!"roots{i}.json")) >>= Lean.fromJson? (α := Slots))
    let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ s!"decoded{i}.json")) >>= Lean.fromJson? (α := List Decl))
    let raw ← IO.FS.readFile (dir ++ s!"roots{i}.rbs")
    unless valid slots fields rows raw do throw (IO.userError s!"mismatch {i}")
    for d in rows do
      let bad := rows.map fun r => if r = d then {r with tags := ["::Object"]} else r
      if valid slots fields bad (renderRows bad) || valid slots fields rows (raw ++ "\n") then
        throw (IO.userError "unexpected acceptance")
