import SiteContract
open OriginPool BoundRead
namespace AnchoredOrigins

structure Entry where
  path : String
  aliasLine : Option Nat
  origin : Origin
  deriving Lean.FromJson

def source (entries : List Entry) (o : Origin) :=
  (entries.filter fun e => e.origin.owner == o.owner && e.origin.name == o.name).map
    Entry.origin == [o]

def anchored (entries : List Entry) (f : File) :=
  f.origins.size == 34 && f.origins.toList.all (source entries)

theorem external {i : Nat} (ok : anchored entries f = true) (atIndex : f.origins[i]? = some o) :
    ∃ e ∈ entries, e.origin = o := by
  have mem : o ∈ f.origins.toList := by simpa using Array.mem_of_getElem? atIndex
  have one := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 o mem
  unfold source at one
  have hit := beq_iff_eq.mp one
  have contains : o ∈ (entries.filter fun e => e.origin.owner == o.owner &&
      e.origin.name == o.name).map Entry.origin := by simp [hit]
  obtain ⟨e,he,eq⟩ := List.mem_map.mp contains
  exact ⟨e,(List.mem_filter.mp he).1,eq⟩

def names (inv : ScopeRead.Inventory) :=
  ((inv.needs.map fun d => (d.provider,d.name)).eraseDups).mergeSort fun a b => decide (a.1 < b.1 ∨ (a.1 = b.1 ∧ a.2 ≤ b.2))

def ordered (inv : ScopeRead.Inventory) (f : File) :=
  (f.origins.toList.map fun o => (o.owner,o.name)) == names inv

def verify (entries : List Entry) (f : File) (inv : ScopeRead.Inventory)
    (c : TemplateArgs.Call) (s : SiteBlock.Site) (raw : String) :=
  anchored entries f && ordered inv f && SiteContract.verify f inv c s raw

theorem verified (ok : verify entries f inv c s raw = true) :
    SiteContract.Contract f c s raw ∧
      ∀ (i : Nat) o, f.origins[i]? = some o → ∃ e ∈ entries, e.origin = o := by
  obtain ⟨av,v⟩ := Bool.and_eq_true_iff.mp ok
  have a := (Bool.and_eq_true_iff.mp av).1
  exact ⟨SiteContract.verified v,fun _ _ h => external a h⟩

def header (lines : List String) (e : Entry) : Bool := Id.run do
  let o := e.origin
  let some line := lines[o.line-1]? | return false
  let text := line.trimAscii.toString
  let name := "def " ++ o.original
  unless o.line > 0 && (text == name || text.startsWith (name ++ "(")) do return false
  match e.aliasLine with
  | none => return o.name == o.original
  | some n =>
    let some decl := lines[n-1]? | return false
    return n > o.line && decl.trimAscii.toString ==
      "alias_method :" ++ o.name ++ ", :" ++ o.original

def digest (path : System.FilePath) : IO String := do
  let res ← IO.Process.output {cmd := "sha256sum",args := #["--",path.toString]}
  unless res.exitCode == 0 do throw (IO.userError "digest")
  return (res.stdout.take 64).toString

def load (app rails path : System.FilePath) : IO (List Entry) := do
  unless (← digest path) == "acc3f0bf4a702184f5a79c18e2851a72245674639afb292dfd0d2c19ef4ab327" do
    throw (IO.userError "unapproved origin manifest")
  let entries ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile path) >>= Lean.fromJson? (α := List Entry))
  for name in (entries.map Entry.path).eraseDups do
    let file := (if name.startsWith "actiontext/" then rails else app) / name
    let sha ← digest file
    let lines := (← IO.FS.readFile file).splitOn "\n"
    for e in entries.filter (·.path == name) do
      unless e.origin.digest == sha && header lines e do throw (IO.userError s!"source drift {name} {e.origin.name}")
  return entries

theorem indexed {i : Nat} (ok : verify entries f inv c s raw = true)
    (entry : f.origins[i]? = some o) :
    (names inv)[i]? = some (o.owner,o.name) := by
  have order := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).2
  unfold ordered at order
  rw [← beq_iff_eq.mp order,List.getElem?_map]
  simp [entry]

def replaceAt (f : File) (i : Nat) (o : Origin) : File :=
  { f with origins := f.origins.set! i o
           methods := f.methods.mapIdx fun j m => if j == i then {m with source := o} else m
           pool := f.pool.map fun e => if e.entry.methodId == i then {e with source := some o} else e }

#print axioms indexed
#print axioms verified
end AnchoredOrigins
open AnchoredOrigins
def main (args : List String) : IO Unit := do
  let entries ← AnchoredOrigins.load args[0]! args[1]! args[2]!
  let f ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[3]!) >>= Lean.fromJson? (α := File))
  let inv ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[4]!) >>= Lean.fromJson? (α := ScopeRead.Inventory))
  unless anchored entries f && ordered inv f && ScopeRead.validate f inv do throw (IO.userError "unbound")
  let mut n := 0
  for (o,i) in f.origins.toList.zipIdx do
    let some borrowed := f.origins[(i+1)%34]? | throw (IO.userError "absent")
    for fake in [{o with original := "wrong"}, {o with line := o.line+1},
        {o with owner := "wrong"}, {o with name := "wrong"}, {o with digest := "changed"}, borrowed] do
      let alt := replaceAt f i fake
      if anchored entries alt && ordered inv alt then throw (IO.userError "accepted drift")
      n := n+1
  IO.println (entries.length, f.origins.size,n)
