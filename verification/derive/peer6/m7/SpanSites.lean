import SiteBlockCore
namespace SpanSites

structure Template where
  path : String
  code : Option String
  deriving Lean.FromJson
structure Facts where
  templates : List Template
  deriving Lean.FromJson
structure Span where
  finish : Nat
  opening : Option Nat
  last : Option Nat
  stop : Option Nat
  deriving Lean.FromJson
structure Caller where
  path : String
  offset : Nat
  method : String
  params : String
  deriving Lean.FromJson
structure Packet where
  caller : Caller
  deriving Lean.FromJson
structure Evidence where
  site : Packet
  child : Option Packet
  deriving Lean.FromJson
structure Record where
  tail : Option Evidence
  deriving Lean.FromJson

def slice (src : ByteArray) (i j : Nat) := String.fromUTF8? (src.extract i j)

def frozen (text : String) :=
  match text.splitOn "'" with
  | ["@output_buffer.safe_append=",body,".freeze"] => !body.endsWith "\\"
  | _ => false

def position (s : SiteBlock.Site) (p : Caller) :=
  p.path == s.path && p.offset == s.offset && p.method == s.name

def bodyCheck (src : ByteArray) (s : SiteBlock.Site) (r : Record) (p : Span)
    (all : List (SiteBlock.Site × Span)) : Bool := Id.run do
  let start := s.offset + s.name.utf8ByteSize
  unless !s.name.isEmpty && start <= p.finish && p.finish <= src.size &&
      slice src s.offset start == some s.name do return false
  match s.tail,r.tail,p.opening,p.last,p.stop with
  | none,none,none,none,none => return !s.block
  | some w,some t,some i,some j,some k =>
    unless s.block && position s t.site.caller && start <= i && i < j && j < k &&
        k < p.finish && BlockResult.check w do return false
    let some body := slice src i j | return false
    let some stmt := slice src j k | return false
    let some ending := slice src k p.finish | return false
    let close := ending.trimAscii.toString
    unless close == "end" || (close.startsWith ";" && (close.drop 1).trimAscii.toString == "end") do return false
    unless (body.startsWith "do ; " && t.site.caller.params == "ignore") ||
      (body.startsWith "do |form| ; " && t.site.caller.params == "one") do return false
    match t.child,w.child with
    | none,none => return w.literal && frozen stmt
    | some child,some q =>
      let pre := "@output_buffer.append=  "
      return !w.literal && stmt.startsWith pre &&
        child.caller.offset == j + pre.utf8ByteSize && child.caller.path == s.path &&
        child.caller.method == q.name &&
        all.any fun (inner,span) => position inner child.caller && span.finish == k && inner.block
    | _,_ => return false
  | _,_,_,_,_ => return false

def check (src : ByteArray) (s : SiteBlock.Site) (r : Record) (p : Span)
    (all : List (SiteBlock.Site × Span)) :=
  let stop := s.offset + s.name.utf8ByteSize
  s.offset > 0 && slice src (s.offset-1) s.offset == some " " &&
    [some "(",some " "].contains (slice src stop (stop+1)) &&
    slice src s.offset stop == some s.name && bodyCheck src s r p all

theorem token (ok : check src s r p all = true) :
    slice src s.offset (s.offset + s.name.utf8ByteSize) = some s.name := by
  exact beq_iff_eq.mp (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).2

#print axioms token
end SpanSites
open SpanSites
def main (args : List String) : IO Unit := do
  let read := fun (i : Nat) => IO.FS.readFile (args.drop i).head!
  let f ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := Facts))
  let rows ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := List SiteBlock.Site))
  let rs ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := List Record))
  let spans ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson? (α := List Span))
  let all := rows.zip spans
  unless rows.length == 88 && spans.length == 88 && rs.length == 88 &&
      (rows.map fun s => (s.path,s.offset)).eraseDups.length == 88 do throw (IO.userError "inventory")
  for ((s,p),r) in all.zip rs do
    let [t] := f.templates.filter (fun t => t.path == s.path) | throw (IO.userError s.path)
    let some code := t.code | throw (IO.userError "missing")
    let src := ("def render_template\n" ++ code ++ "\nend").toUTF8
    unless check src s r p all do throw (IO.userError s!"bad {s.path} {s.name}")
    if check src {s with offset := s.offset + 1} r p all then throw (IO.userError "shift")
    if s.block then
      if check src s r {p with finish := p.finish-1} all ||
          check src s r {p with last := p.last.map (·+1)} all ||
          check src s r {p with opening := none} all then throw (IO.userError "stale block")
  IO.println (rows.length, rows.length + 3 * (rows.filter (·.block)).length)
