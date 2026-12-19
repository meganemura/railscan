import Lean
namespace SearchExtras
inductive What where
  | stories | comments
  deriving DecidableEq
inductive Order where
  | newest | relevance | score
structure Params where
  q : Option String
  what : What
  order : Order
  page : Int

def initParams (q : Option String) (what order : String) (i : Int) : Params :=
  ⟨q, if what == "stories" then .stories else .comments,
    if order == "relevance" then .relevance else if order == "score" then .score else .newest,
    if i == 0 then 1 else i⟩

inductive Count where
  | scalar (n : Int)
  | grouped (keys : List Int)
def finalize : Count → Int
  | .scalar n => n
  | .grouped xs => xs.length
inductive Stage where
  | visible | converting
inductive Reach : Stage → Count → Prop where
  | initial : Reach .visible (.scalar n)
  | invalid : Reach .visible (.scalar 0)
  | story : Reach .visible (.scalar n)
  | comment : Reach .converting c
  | finished : Reach .converting c → Reach .visible (.scalar (finalize c))
  | unchanged : Reach .visible c → Reach .visible c

theorem atRead (h : Reach .visible c) : ∃ n, c = .scalar n := by
  cases c with
  | scalar n => exact ⟨n,rfl⟩
  | grouped xs =>
    generalize hs : Stage.visible = s at h
    generalize hc : Count.grouped xs = t at h
    induction h <;> simp_all
example : Reach .converting (.grouped []) ∧ ¬ Reach .visible (.grouped []) := by
  refine ⟨.comment,fun h => ?_⟩
  obtain ⟨_,e⟩ := atRead h
  contradiction

def pages (n : Int) :=
  let total := if n == -1 || n > 20*20 then 20*20 else n
  (total-1)/20+1

inductive Key where
  | term | shortword | quoted | other
  deriving DecidableEq
inductive Method where
  | init | max | per | params | pages | flatten | short | strip | terms | count | model
  deriving DecidableEq, Lean.FromJson
inductive V where
  | ignored
  | record (p : Params)
  | number (n : Int)
  | text (s : String)
  | nil
  | flag (b : Bool)
  | klass (w : What)

def record := "{ q: ::String | nil, what: :stories | :comments, order: :newest | :relevance | :score, page: ::Integer }"
def tag : V → String
  | .ignored => "void"
  | .record _ => record
  | .number _ => "::Integer"
  | .text _ => "::String"
  | .nil => "nil"
  | .flag _ => "bool"
  | .klass .stories => "singleton(::Story)"
  | .klass .comments => "singleton(::Comment)"

def returns (exactKeys : Bool) : Method → List String
  | .init => ["void"]
  | .max | .per | .pages | .count => ["::Integer"]
  | .params => [record]
  | .flatten => if exactKeys then ["::String"] else ["::String","nil"]
  | .short => ["bool"]
  | .strip | .terms => ["::String"]
  | .model => ["singleton(::Story)","singleton(::Comment)"]

inductive Normal (exactKeys : Bool) : Method → V → Prop where
  | init : Normal exactKeys .init .ignored
  | max : Normal exactKeys .max (.number (20*20))
  | per : Normal exactKeys .per (.number 20)
  | params : Normal exactKeys .params (.record (initParams q w o i))
  | pages : Reach .visible c → Normal exactKeys .pages (.number (SearchExtras.pages (finalize c)))
  | flatten : (exactKeys = true → k ≠ Key.other) →
      Normal exactKeys .flatten (if k == .other then .nil else .text rendered)
  | short : Normal exactKeys .short (.flag (k == Key.shortword))
  | strip : Normal exactKeys .strip (.text stripped)
  | terms : Normal exactKeys .terms (.text joined)
  | count : Reach .visible (.scalar n) → Normal exactKeys .count (.number n)
  | model : Normal exactKeys .model (.klass w)

theorem inclusion (run : Normal exactKeys m v) : tag v ∈ returns exactKeys m := by
  cases run with
  | flatten h => split <;> cases exactKeys <;> simp_all [returns,tag]
  | @model w => cases w <;> simp [returns,tag]
  | _ => simp [returns,tag]

theorem countRead (h : Reach .visible c) :
    ∃ n, c = .scalar n ∧ Normal mode .count (.number n) := by
  obtain ⟨n,rfl⟩ := atRead h
  exact ⟨n,rfl,.count h⟩
#print axioms inclusion
#print axioms countRead
end SearchExtras

namespace SearchExtras
def textish := "::String | ::Parslet::Slice"
def leaf := "{ term: " ++ textish ++ " } | { shortword: " ++ textish ++ " }"
def title := leaf ++ " | { quoted: ::Array[" ++ leaf ++ "] }"
def input : Method → String
  | .init => "::ActionController::Parameters | { results_count: ::Integer }, ::User | nil"
  | .flatten | .short => title
  | .strip | .terms => textish
  | _ => ""

def name : Method → String
  | .init => "initialize"
  | .max => "max_matches"
  | .per => "per_page"
  | .params => "to_param"
  | .pages => "page_count"
  | .flatten => "flatten_title"
  | .short => "title_shortword?"
  | .strip => "strip_operators"
  | .terms => "strip_short_terms"
  | .count => "results_count"
  | .model => "searched_model"

def methods : List Method :=
  [.init,.max,.per,.params,.pages,.flatten,.short,.strip,.terms,.count,.model]

structure Evidence where
  names : List String
  completeCount : Bool
  closedKeys : Bool
  stable : Bool
  deriving Lean.FromJson

def emit (e : Evidence) (m : Method) : Option (List String) := do
  guard (e.names == methods.map name && e.stable)
  guard (e.completeCount || (m != .count && m != .pages))
  return returns e.closedKeys m

theorem typed (run : Normal e.closedKeys m v) (ok : emit e m = some ts) : tag v ∈ ts := by
  simp [emit,Option.bind_eq_some_iff] at ok
  obtain ⟨_,_,rfl⟩ := ok
  exact inclusion run
#print axioms typed
end SearchExtras
open SearchExtras
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let inputs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "extra_inputs.json")) >>= Lean.fromJson? (α := List Evidence))
  for e in inputs, i in [:inputs.length] do
    let mut text := "class ::Search\n"
    for m in methods do
      if let some ts := emit e m then
        let vis := if m == .init then "private " else ""
        text := text ++ "  " ++ vis ++ "def " ++ name m ++ ": (" ++ input m ++ ") -> (" ++ String.intercalate " | " ts ++ ")\n"
    IO.FS.writeFile (dir ++ s!"extra{i}.rbs") (text ++ "end\n")
