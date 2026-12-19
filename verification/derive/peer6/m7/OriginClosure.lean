import AuthorsCore
open AuthoredOrigins

namespace OriginClosure
structure Ref where
  path : String
  line : Nat
  digest : String
  text : String
  deriving Lean.FromJson

structure Event where
  kind : String
  owner : String
  single : Bool
  field : String
  deps : List Ref
  deriving Lean.FromJson

def selectors (e : Event) : List String :=
  let s := e.field
  match e.kind with
  | "helper_method" => (s.drop 15).toString.splitOn ", :"
  | "delegate" => [((s.drop 10).toString.splitOn ", ").head!]
  | "positioned" => [((s.drop 15).toString.splitOn " ").head!]
  | "direct" => [(((s.drop 4).toString.replace "self." "").splitOn " ").head!]
  | "tag" => if s.startsWith "alias_method :" then [((s.drop 14).toString.splitOn ",").head!]
      else [((s.drop 4).toString.splitOn "(").head!]
  | "isolate" => if s.startsWith "class_eval" then [((s.drop 16).toString.splitOn ";").head!]
      else [((s.drop 15).toString.splitOn ")").head!]
  | "struct" => [s]
  | _ => []

def relevant (e : Event) (r : Row) : Bool :=
  let owner := if e.kind == "helper_method" then e.owner ++ "::HelperMethods" else e.owner
  !e.deps.isEmpty && (selectors e).any (fun name =>
    r.key.drop 1 == [owner,toString e.single,name])

def evidence (r : Row) (ms : List Macro) (events : List Event) : Option (List String) :=
  match identify r ms, events.filter (relevant · r) with
  | some (kind,path,_),[] =>
    if kind == "has_markdown" then some [path,"lib/rails_ext/action_text_has_markdown.rb"]
    else some [path]
  | none,[e] =>
    if r.direct.isEmpty && r.prism.isEmpty then some (e.deps.map Ref.path).eraseDups else none
  | _,_ => none

def keep (deps : List String) (retired : List String) :=
  !deps.isEmpty && deps.all (fun p => !retired.contains p)

theorem withdraw (live : keep deps retired = true) (need : file ∈ deps) :
    file ∉ retired := by
  have all := (Bool.and_eq_true_iff.mp live).2
  simpa using List.all_eq_true.mp all file need

theorem macroDependency (hit : evidence r ms es = some deps)
    (only : es.filter (relevant · r) = [e]) (ref : p ∈ e.deps) :
    p.path ∈ deps := by
  unfold evidence at hit
  rw [only] at hit
  cases h : identify r ms with
  | some a => simp [h] at hit
  | none =>
    simp only [h] at hit
    split at hit
    next => cases hit; simp only [List.mem_eraseDups]; exact List.mem_map.mpr ⟨p,ref,rfl⟩
    next => contradiction
#print axioms macroDependency
#print axioms withdraw
end OriginClosure
open OriginClosure

def readPinned (path : System.FilePath) (sha : String) : IO String := do
  let out ← IO.Process.output {cmd := "sha256sum",args := #["--",path.toString]}
  unless out.exitCode == 0 && (out.stdout.take 64).toString == sha do
    throw (IO.userError s!"changed {path}")
  IO.FS.readFile path

def main (args : List String) : IO Unit := do
  let app := System.FilePath.mk args[0]!
  let rails := System.FilePath.mk args[1]!
  let a ← readPinned args[2]! "c53ee69f2d1f13c5de79eb682b9c743fe63c318e32e9c031fc208ed5244de4c0"
  let b ← readPinned args[3]! "5ce3e690906db0194b4db8799c4d22cf931b10cea83eba03f165211d69d18bef"
  let inv ← IO.ofExcept (Lean.Json.parse a >>= Lean.fromJson? (α := Inventory))
  let events ← IO.ofExcept (Lean.Json.parse b >>= Lean.fromJson? (α := List Event))
  let ms ← IO.ofExcept (inv.macros.mapM decode)
  for e in events do
    unless e.deps.any (fun p => p.text.contains e.field) do throw (IO.userError e.field)
    for p in e.deps do
      let root := if p.path.startsWith "actiontext/" || p.path.startsWith "railties/" then rails else app
      let source ← readPinned (root / p.path) p.digest
      let some line := (source.splitOn "\n")[p.line-1]? | throw (IO.userError p.path)
      unless line.trimAscii.toString == p.text do throw (IO.userError p.text)
  let mut links := #[]
  let mut failed := []
  for row in inv.rows do
    match evidence row ms events with
    | none => failed := row.key.drop 1 :: failed
    | some paths => links := links.push (row.key,paths)
  unless failed.isEmpty do throw (IO.userError s!"open {failed}")
  let all := (links.toList.flatMap Prod.snd).eraseDups
  let lost := all.map fun path =>
    (path,(links.toList.filter fun pair => !keep pair.2 [path]).map Prod.fst)
  unless links.size == 613 && lost.all (fun kv => !kv.2.isEmpty) do throw (IO.userError "incomplete")
  IO.FS.writeFile args[4]! (Lean.toJson (links,lost)).compress
  IO.println (links.size,all.length,(links.toList.filter fun x => x.2.length > 1).length)
