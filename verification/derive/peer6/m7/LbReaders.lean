import ReaderBypass
namespace LbReaders
open ReaderBypass
structure Write where
  kind : String
  index : Option Nat
  init : Bool
  deriving Lean.FromJson
structure Field where
  owner : String
  name : String
  «macro» : String
  writes : List Write
  deriving Lean.FromJson
abbrev Slots := Array (Option String)
-- Output grammar after erasing unnamed punctuation and noncapturing space.
inductive Shape where
  | slice
  | named (child : Shape)
  | many (child : Shape)
  | alt (left right : Shape)

def render : Shape → String
  | .slice => "::Parslet::Slice"
  | .named child => "::Hash[::Symbol, " ++ render child ++ "]"
  | .many child => "::Array[" ++ render child ++ "]"
  | .alt l r => render l ++ " | " ++ render r

def grammar : Shape :=
  let leaf := Shape.named .slice
  let quoted := Shape.named (.many leaf)
  let nested := Shape.named (.alt leaf quoted)
  .many (.alt leaf (.alt quoted nested))

inductive Tree where
  | slice (text : String)
  | named (key : String) (value : Tree)
  | many (values : List Tree)

inductive Parse : Shape → Tree → Prop where
  | token : Parse .slice (.slice s)
  | bind : Parse a t → Parse (.named a) (.named k t)
  | left : Parse a t → Parse (.alt a b) t
  | right : Parse b t → Parse (.alt a b) t
  | empty : Parse (.many a) (.many [])
  | cons : Parse a t → Parse (.many a) (.many ts) → Parse (.many a) (.many (t :: ts))

def accepts : Shape → Tree → Prop
  | .slice, .slice _ => True
  | .named a, .named _ t => accepts a t
  | .many a, .many ts => ∀ t ∈ ts, accepts a t
  | .alt a b, t => accepts a t ∨ accepts b t
  | _, _ => False

theorem parseSound (h : Parse a t) : accepts a t := by
  induction h with
  | token => trivial
  | bind _ ih => exact ih
  | left _ ih => exact Or.inl ih
  | right _ ih => exact Or.inr ih
  | empty => simp [accepts]
  | cons _ _ head tail =>
    simp only [accepts] at tail ⊢
    intro x mem
    rcases List.mem_cons.mp mem with rfl | m
    · exact head
    · exact tail x m
#print axioms parseSound

def payload (slots : Slots) (w : Write) : Option (List String) := do
  match w.kind with
  | "parser" => return [render grammar]
  | "textParam" | "remoteIp" => return ["::String","nil"]
  | "literalText" => return ["::String"]
  | "sessionUser" => return ["::User","nil"]
  | "userId" => return ["::Integer","nil"]
  | "tagArray" => return ["::Array[::Tag]"]
  | "voteLiteral" => return ["{ vote: ::Integer }"]
  | "voteIndex" => return ["{ vote: ::Integer, reason: ::String }","nil"]
  | "firstVote" => return ["::Vote","nil"]
  | "groupIndex" => return ["::Array[::Vote]","nil"]
  | "createdMail" => return ["::ModMail"]
  | "keyTest" => return ["bool"]
  | "replyMap" => return ["::Hash[::Integer | nil, bool]"]
  | "nil" => return ["nil"]
  | "true" => return ["true"]
  | "classInput" =>
    let some i := w.index | none
    let some (some ty) := slots[i]? | none
    let classes := ["singleton(::Comment)","singleton(::Hat)","singleton(::Message)","singleton(::ModMail)","singleton(::Story)"]
    guard (ty == String.intercalate " | " classes)
    return classes
  | "integer" | "inc" => return ["::Integer"]
  | "symbol" => return ["::Symbol"]
  | "arg" | "call" =>
    let some i := w.index | none
    let some (some ty) := slots[i]? | none
    match ty with
    | "::String" | "::Integer" | "::ActiveSupport::Duration" => return [ty]
    | "::String?" | "::String | nil" => return ["::String","nil"]
    | "::User | nil" => return ["::User","nil"]
    | "::Time | ::ActiveSupport::TimeWithZone" => return ["::Time","::ActiveSupport::TimeWithZone"]
    | _ => none
  | _ => none

def derive (closed : Bool) (slots : Slots) (e : Entry) (f : Field) : Option (List String) := do
  guard ((f.«macro» == "attr_reader" || (closed && f.«macro» == "attr_accessor")) && !f.writes.isEmpty)
  guard (!(f.writes.any fun w => w.kind == "inc") || f.writes.any (fun w => w.init && w.kind == "integer"))
  let parts ← f.writes.mapM (payload slots)
  let absent := !(f.writes.any Write.init && nonNil e)
  return (parts.flatten ++ (if absent then ["nil"] else [])).eraseDups

theorem emitted (h : derive closed slots e f = some ts) :
    ∃ parts, f.writes.mapM (payload slots) = some parts ∧
    ts = (parts.flatten ++ (if !(f.writes.any Write.init && nonNil e) then ["nil"] else [])).eraseDups := by
  unfold derive at h
  simp [Option.bind_eq_some_iff] at h
  obtain ⟨a,ha,eq⟩ := h.2.2
  exact ⟨a,ha,by simpa using eq.symm⟩

theorem hasPayload {ws : List Write} (ok : ws.mapM (payload slots) = some parts)
    (mem : w ∈ ws) : ∃ xs ∈ parts, payload slots w = some xs := by
  induction ws generalizing parts with
  | nil => simp at mem
  | cons x xs ih =>
    simp [List.mapM_cons,Option.bind_eq_some_iff] at ok
    obtain ⟨a,ha,b,hb,rfl⟩ := ok
    rcases List.mem_cons.mp mem with rfl | m
    · exact ⟨a,by simp,ha⟩
    · obtain ⟨c,hc,eq⟩ := ih hb m
      exact ⟨c,List.mem_cons_of_mem _ hc,eq⟩

inductive Read (slots : Slots) (e : Entry) (f : Field) : String → Prop where
  | absent : (f.writes.any Write.init = false ∨ Reaches e none) → Read slots e f "nil"
  | stored : w ∈ f.writes → payload slots w = some xs → t ∈ xs → Read slots e f t

theorem sound (h : derive closed slots e f = some ts) (r : Read slots e f t) : t ∈ ts := by
  obtain ⟨parts,ok,rfl⟩ := emitted h
  cases r with
  | stored m eq inside =>
    obtain ⟨xs,hx,he⟩ := hasPayload ok m
    rw [eq] at he
    cases he
    simp only [List.mem_eraseDups,List.mem_append]
    exact .inl (List.mem_flatten.mpr ⟨_,hx,inside⟩)
  | absent reason =>
    have bad : (f.writes.any Write.init && nonNil e) = false := by
      rcases reason with no | reach
      · simp [no]
      · have fail : nonNil e ≠ true := by
          intro yes
          have v := (exactCriterion e).mp yes none reach
          simp [ReaderPhase.fits] at v
        simp [fail]
    simp [bad]
#print axioms sound
end LbReaders
open LbReaders
def main (args : List String) : IO Unit := do
  let fields ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Field))
  let slots ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := Slots))
  unless fields.length == 33 && slots.size == 1143 do throw (IO.userError "inventory")
  let closed := args[4]? == some "closed"
  let mode := args[3]?
  let env : ReaderBypass.Entry := ⟨mode == some "allocate",true,mode == some "shadow"⟩
  let mut text := ""
  for o in (fields.map Field.owner).eraseDups do
    let mut lines := ""
    for f in fields.filter (·.owner == o) do
      if let some ts := derive closed slots env f then
        if ts.isEmpty then throw (IO.userError "empty")
        lines := lines ++ "  def " ++ f.name ++ ": () -> (" ++ String.intercalate " | " ts ++ ")\n"
        for w in f.writes do
          if let some i := w.index then
            if (derive closed (slots.setIfInBounds i none) env f).isSome then throw (IO.userError "dependency")
    if !lines.isEmpty then text := text ++ "class " ++ o ++ "\n" ++ lines ++ "end\n"
  IO.FS.writeFile args[2]! text

namespace LbReaders
open ReaderBypass
-- The history includes any setter not represented by a source write.
-- In an open world there is no restriction on the tag it can store.
inductive History (slots : Slots) (e : Entry) (f : Field) (closed : Bool) : List String → String → Prop where
  | initial : (f.writes.any Write.init = false ∨ Reaches e none) → History slots e f closed [] "nil"
  | write : w ∈ f.writes → payload slots w = some xs → t ∈ xs →
      History slots e f closed log old → History slots e f closed (old :: log) t
  | constructed : w ∈ f.writes → w.init = true → payload slots w = some xs →
      t ∈ xs → History slots e f closed [] t
  | increment : History slots e f closed log "::Integer" →
      History slots e f closed ("::Integer" :: log) "::Integer"
  | external : closed = false → f.«macro» = "attr_accessor" → History slots e f closed log t

theorem historySound (ok : derive closed slots e f = some ts)
    (run : History slots e f closed log t) : t ∈ ts := by
  induction run with
  | initial h => exact sound ok (.absent h)
  | constructed m _ eq i | write m eq i _ _ => exact sound ok (.stored m eq i)
  | increment _ ih => exact ih
  | external openWorld setter =>
    simp [derive,openWorld,setter,guard] at ok
    cases ok

example (slots : Slots) (e : Entry) (f : Field) (setter : f.«macro» = "attr_accessor") :
    History slots e f false [] "::Object" := .external rfl setter
#print axioms historySound
end LbReaders

namespace LbReaders
theorem allReads (ok : derive closed slots e f = some ts)
    (run : History slots e f closed log t) : ∀ tag ∈ t :: log, tag ∈ ts := by
  induction run with
  | initial h => simpa using sound ok (.absent h)
  | constructed m _ eq i => simpa using sound ok (.stored m eq i)
  | write m eq i _ ih =>
    intro tag mem
    rcases List.mem_cons.mp mem with rfl | earlier
    · exact sound ok (.stored m eq i)
    · exact ih _ earlier
  | increment _ ih =>
    intro tag mem
    rcases List.mem_cons.mp mem with rfl | earlier
    · exact ih _ (by simp)
    · exact ih _ earlier
  | external openWorld setter =>
    simp [derive,openWorld,setter,guard] at ok
    cases ok
#print axioms allReads
end LbReaders
