import WholeCore
open Whole
namespace AuthoredOrigins

abbrev Pos := String × Nat
structure Row where
  key : List String
  prism : List Pos
  direct : List Pos
  deriving Lean.FromJson
structure Macro where
  owner : String
  kind : String
  field : String
  file : String
  line : Nat

def methods (m : Macro) : List (String × String) :=
  let names := [("false",m.field),("false",m.field ++ "=")]
  match m.kind with
  | "attr_reader" => [("false",m.field)]
  | "attr_accessor" => names
  | "has_markdown" => names ++ [("false",m.field ++ "?")]
  | "cattr_accessor" | "mattr_accessor" =>
    names ++ [("true",m.field),("true",m.field ++ "=")]
  | _ => []

def emitted (r : Row) (m : Macro) :=
  match r.key with
  | [_,owner,side,name] => owner == m.owner && (methods m).contains (side,name)
  | _ => false

def identify (r : Row) (ms : List Macro) : Option (String × Pos) := do
  guard (r.prism == r.direct)
  match r.direct,ms.filter (emitted r) with
  | [p],[] => return ("def",p)
  | [],[m] => return (m.kind,m.file,m.line)
  | _,_ => none

theorem grounds (hit : identify r ms = some (kind,p)) :
    (r.direct = [p] ∧ r.prism = [p] ∧ kind = "def") ∨
    (r.direct = [] ∧ r.prism = [] ∧ ∃ m ∈ ms, emitted r m = true ∧
      m.kind = kind ∧ (m.file,m.line) = p) := by
  unfold identify at hit
  by_cases same : r.prism = r.direct
  · simp [same] at hit
    split at hit
    next q one _ =>
      cases hit
      exact .inl ⟨one,same.trans one,rfl⟩
    next m empty unique =>
      have mem : m ∈ ms.filter (emitted r) := by rw [unique]; simp
      obtain ⟨inside,ok⟩ := List.mem_filter.mp mem
      cases hit
      exact .inr ⟨empty,same.trans empty,m,inside,ok,rfl,rfl⟩
    next => contradiction
  · simp [same,guard] at hit; contradiction

structure Inventory where
  rows : List Row
  macros : List (List Lean.Json)
  files : Lean.Json
  deriving Lean.FromJson

def decode (xs : List Lean.Json) : Except String Macro := do
  let [a,b,c,d,e] := xs | throw "macro"
  return ⟨← Lean.fromJson? a, ← Lean.fromJson? b, ← Lean.fromJson? c, ← Lean.fromJson? d, ← Lean.fromJson? e⟩

def header (r : Row) (line : String) :=
  match r.key with
  | [_,_,side,name] =>
    let s := line.trimAscii.toString
    let accepts := fun (p : String) => s == p || s.startsWith (p ++ "(") || s.startsWith (p ++ " ")
    accepts ("def " ++ name) || (side == "true" && accepts ("def self." ++ name))
  | _ => false

#print axioms grounds
end AuthoredOrigins
open AuthoredOrigins

def main (args : List String) : IO Unit := do
  let read := fun (i : Nat) => IO.FS.readFile (args.drop i).head!
  let inv ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := Inventory))
  let ms ← IO.ofExcept (inv.macros.mapM decode)
  let (expected,decoded) ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson? (α := List Entry × List Entry))
  let (before,after) ← IO.ofExcept (Lean.Json.parse (← read 3) >>= Lean.fromJson? (α := List Entry × List Entry))
  unless check expected decoded && check before after && after.length == 613 &&
      expected.length == 613 && inv.rows.length == 613 do throw (IO.userError "inventory")
  let mut files : Std.HashMap String (Array String) := {}
  for (path,sha) in (← IO.ofExcept inv.files.getObj?).toList do
    let file := System.FilePath.mk args[0]! / path
    let sum ← IO.Process.output {cmd := "sha256sum", args := #["--",file.toString]}
    unless sum.exitCode == 0 && (sum.stdout.take 64).toString == (← IO.ofExcept sha.getStr?) do
      throw (IO.userError path)
    files := files.insert path ((← IO.FS.readFile file).splitOn "\n").toArray
  unless files.size == 202 do throw (IO.userError "files")
  for m in ms do
    let some txt := (files.getD m.file #[])[m.line-1]? | throw (IO.userError m.file)
    unless txt.trimAscii.toString.startsWith (m.kind ++ " ") &&
        ((txt.replace "," " ").splitOn " ").contains (":" ++ m.field) do throw (IO.userError txt)
  let mut modes := []
  for ((row,e),actual) in (inv.rows.zip decoded).zip after do
    let (key,_) ← IO.ofExcept (Lean.Json.parse actual.key >>= Lean.fromJson? (α := String × String))
    unless (Lean.toJson row.key).compress == e.key && key == e.key &&
        actual.branches == e.branches do throw (IO.userError e.key)
    match identify row ms with
    | none => modes := "gap"::modes
    | some (kind,path,line) =>
      if kind == "def" then
        let some txt := (files.getD path #[])[line-1]? | throw (IO.userError path)
        unless header row txt do throw (IO.userError txt)
      modes := kind::modes
  IO.println (modes.eraseDups.map fun k => (k,modes.count k))
  unless modes.count "def" == 550 && modes.count "gap" == 25 do throw (IO.userError "source drift")
