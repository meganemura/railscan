import Lean.Data.Json
namespace ViewChain
inductive Result where
  | safe | absent | builder | content | text | maybeText | flag
  deriving DecidableEq

structure Rule where
  name : String
  tails : List String
  deriving Lean.FromJson

def primitive : String → Option Result
  | "tag" | "safe_join" | "javascript_include_tag" => some .safe
  | "provide" => some .absent
  | "newBuilder" => some .builder
  | "gallery" => some .content
  | "chomp" => some .text
  | "sanitize" | "frameHeader" => some .maybeText
  | "present?" | "match?" => some .flag
  | "html_safe" => some .safe
  | _ => none

def infer (rules : List Rule) : Nat → String → Option Result
  | 0, _ => none
  | n+1, key =>
    match primitive key with
    | some t => some t
    | none => do
      let rule ← rules.find? (·.name == key)
      let t ← infer rules n (← rule.tails.head?)
      if rule.tails.all (fun k => infer rules n k == some t) then some t else none

inductive Returns (rules : List Rule) : String → Result → Prop
  | api {k t} : primitive k = some t → Returns rules k t
  | via {k rule child t} : primitive k = none →
      rules.find? (·.name == k) = some rule → child ∈ rule.tails →
      Returns rules child t → Returns rules k t

theorem sound {rules n k t v} (h : infer rules n k = some t)
    (r : Returns rules k v) : v = t := by
  induction r generalizing n with
  | api p =>
    cases n with
    | zero => contradiction
    | succ => simpa [infer,p] using h
  | via p find mem _ ih =>
    cases n with
    | zero => contradiction
    | succ n =>
      simp [infer,p,find,Option.bind_eq_some_iff] at h
      obtain ⟨_,_,_,all⟩ := h
      exact ih (all _ mem)
#print axioms sound
end ViewChain

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List ViewChain.Rule))
  IO.println (Lean.toJson (rs.map fun r => match ViewChain.infer rs 5 r.name with
    | some .safe => "::ActiveSupport::SafeBuffer"
    | some .absent => "nil"
    | some .builder => "::Turbo::Streams::TagBuilder"
    | some .content => "::ActionText::Content"
    | some .text => "::String"
    | some .maybeText => "::String?"
    | some .flag => "bool"
    | none => "")).compress
