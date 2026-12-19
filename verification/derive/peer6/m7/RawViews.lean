import FormalCore
open BoundRead TemplateArgs
namespace RawViews

def readSection (text : String) : Option (List (String × String)) := do
  let [_,body] := text.splitOn "\ninterface " | none
  let owner :: tail := body.splitOn "\n" | none
  guard (owner.endsWith "::_View")
  let lines := tail.takeWhile (· != "end")
  guard (tail[lines.length]? == some "end")
  lines.mapM fun line => do
    guard (line.startsWith "  def ")
    let name::parts := (line.drop 6).toString.splitOn ": " | none
    guard (!parts.isEmpty)
    return ((Lean.toJson [owner,name,owner]).compress,String.intercalate ": " parts)

def blocks := ["(?) -> untyped","() -> ::String","() -> untyped",
  "(::ActionView::Helpers::TagHelper::TagBuilder) -> ::String",
  "(::ActionView::Helpers::TagHelper::TagBuilder) -> untyped",
  "(::ActionView::Helpers::FormBuilder) -> ::String",
  "(::ActionView::Helpers::FormBuilder) -> untyped"]

def splitSig (s : String) : Option (String × String × String) := do
  let [args,tail] := s.splitOn ") ?{ " | do
    let [args,res] := s.splitOn ") -> " | none
    guard (args.startsWith "(")
    return (args,"",res)
  let [block,res] := tail.splitOn " } -> " | none
  guard (args.startsWith "(" && blocks.contains block)
  return (args,block,res)

def result (raw : String) : Option (List String) := do
  let (_,_,res) ← splitSig raw
  ReturnRead.tags res

def classification (e : Whole.Entry) (raw : String) : Option Nat := do
  let [s] := e.branches | none
  let (a,_,r) ← splitSig s
  let (a',_,r') ← splitSig raw
  guard (r == r' && (ReturnRead.tags r).isSome)
  return if s == raw then 0 else if a == a' then 1 else 2

def compatible (s raw : String) : Bool :=
  match splitSig raw with
  | some (args,b,r) => !b.isEmpty && s == args ++ ") ?{ (?) -> untyped } -> " ++ r
  | _ => false

def linked (f : File) (c : Call) (raw : String) : Bool :=
  match f.rows[c.idx]? with
  | some r => compatible c.signature raw && result raw == some r.tags
  | none => false

theorem atSite (scope : ScopeRead.validate f inv = true) (ok : live f c = true)
    (link : linked f c raw = true) :
    ∃ m ts, f.methods[c.methodId]? = some m ∧ result raw = some ts ∧
      ∀ v, Result m.rule v → v ∈ ts := by
  obtain ⟨r,q,m,hr,_,hm,_,_,_,_,_,_,safe⟩ := ReadFormals.exactReturn scope ok
  simp [linked,hr] at link
  exact ⟨m,r.tags,hm,link.2,safe⟩

theorem argumentsAgree (ok : compatible sig raw = true) :
    ∃ args block res, splitSig raw = some (args,block,res) ∧ block ≠ "" ∧
      sig = args ++ ") ?{ (?) -> untyped } -> " ++ res := by
  unfold compatible at ok
  split at ok
  next a b r h =>
    simp at ok
    exact ⟨a,b,r,h,ok.1,ok.2⟩
  next => contradiction
#print axioms atSite
#print axioms argumentsAgree
end RawViews
open RawViews TemplateReaderPath ReadFormals
def RawViews.load (args : List String) : IO (File × ScopeRead.Inventory × List Call × Std.HashMap String String) := do
  let read := fun (i : Nat) => IO.FS.readFile (System.FilePath.mk (args.drop i).head!)
  let f ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := BoundRead.File))
  let inv ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := ScopeRead.Inventory))
  let b ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson? (α := Bundle))
  let calls := b.calls.mapIdx fun i c =>
    if [28,29].contains i then RequestSearch.widen c else
    match b.checks.find? (fun q => q.idx == i) with
    | some q => enrich c b.edges q.paths
    | none => c
  unless ScopeRead.validate f inv && b.checks.all (accept f b) && calls.length == 88 do
    throw (IO.userError "invalid scope")
  let (paths,derived) ← IO.ofExcept (Lean.Json.parse (← read 3) >>= Lean.fromJson?
    (α := List String × List (String × String)))
  let mut map : Std.HashMap String String := {}
  for path in paths do
    let txt ← IO.FS.readFile (System.FilePath.mk args[4]! / path)
    let some entries := readSection txt | throw (IO.userError path)
    for (key,s) in entries do
      if map.contains key then throw (IO.userError key)
      map := map.insert key s
  unless map.size == 1501 && derived.length == 1501 && f.decoded.length == 1501 &&
    f.decoded.all (fun e => map.contains e.key) && (f.decoded.map Whole.Entry.key).eraseDups.length == 1501 do
    throw (IO.userError "inventory")
  let mut groups := []
  for ((r,e),(eff,res)) in (f.rows.zip f.decoded).zip derived do
    if r.proj.query.isSome then
      let raw := map.getD e.key ""
      let some k := classification e raw | throw (IO.userError raw)
      unless raw == eff && result raw == some r.tags && ReturnRead.tags res == some r.tags do
        throw (IO.userError e.key)
      groups := k::groups
  IO.println ([0,1,2].map groups.count)
  let mut checks := []
  for c in calls do
    if let some c := rebuild c then
      unless live f c do continue
      let some entry := f.decoded[c.idx]? | throw (IO.userError "missing")
      let raw := map.getD entry.key ""
      unless linked f c raw && !linked f c (raw ++ "?drift") do throw (IO.userError raw)
      checks := (c.signature == raw)::checks
  IO.println (checks.length,checks.count true,checks.count false)
  unless checks.length == 85 && checks.count true == 59 &&
      [0,1,2].map groups.count == [252,171,60] do throw (IO.userError "coverage drift")
  return (f,inv,calls,map)

def main (args : List String) : IO Unit := do
  let _ ← RawViews.load args
