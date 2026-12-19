import Lean.Data.Json

namespace Entry

-- One argument before a normal call of perform. An optional callback may
-- skip its write. Unknown input is distinct from the concrete nil tag.
structure Hook where
  kind : String
  value : String
  deriving Lean.FromJson

abbrev Bound := Option (List String)
def covers (b : Bound) (v : String) : Prop := ∀ xs, b = some xs → v ∈ xs

inductive Step : Hook → String → String → Prop where
  | keep (v) : Step ⟨"keep",""⟩ v v
  | assign (v w) : Step ⟨"assign",w⟩ v w
  | skip (v w) : Step ⟨"maybe",w⟩ v v
  | change (v w) : Step ⟨"maybe",w⟩ v w
  | core : Step ⟨"couponToString",""⟩ "::Coupon" "::String"
  | outside (v w) (other : v ≠ "::Coupon") : Step ⟨"couponToString",""⟩ v w
  | opaque (v w) : Step ⟨"opaque",""⟩ v w

def update (b : Bound) (h : Hook) : Bound :=
  match h.kind with
  | "assign" => some [h.value]
  | "maybe" => b.map (fun xs => (h.value :: xs).eraseDups)
  | "couponToString" => if b = some ["::Coupon"] then some ["::String"] else none
  | "keep" => b
  | _ => none

theorem soundStep {b v w h} (hb : covers b v) (hs : Step h v w) :
    covers (update b h) w := by
  cases hs <;> cases b <;> simp_all [covers,update]
  all_goals intro h; simp_all

inductive Arrive : List Hook → String → String → Prop where
  | here (v) : Arrive [] v v
  | later {h hs a b c} : Step h a b → Arrive hs b c → Arrive (h::hs) a c

theorem sound {hs a c} (path : Arrive hs a c) {initial} (ok : covers initial a) :
    covers (hs.foldl update initial) c := by
  induction path generalizing initial with
  | here => exact ok
  | later step _ ih => exact ih (soundStep ok step)

theorem lateWrite : Arrive [⟨"assign","::String"⟩] "::Coupon" "::String" ∧
    ¬ covers (some ["::Coupon"]) "::String" := by
  exact ⟨.later (.assign ..) (.here _),by simp [covers]⟩

structure Request where
  owner : String
  expected : List String
  live : List String
  initial : Bound
  hooks : List Hook
  deriving Lean.FromJson

def infer (q : Request) : Bound :=
  if q.live = q.expected ∧ q.hooks.length = q.expected.length then
    q.hooks.foldl update q.initial
  else none

theorem guarded {q ts} (ok : infer q = some ts) :
    q.live = q.expected ∧ q.hooks.length = q.live.length ∧
    ∀ a v, covers q.initial a → Arrive q.hooks a v → v ∈ ts := by
  unfold infer at ok
  split at ok
  · rename_i h
    refine ⟨h.1,by rw [h.1,h.2],?_⟩
    intro a v input path
    exact sound path input ts ok
  · contradiction

-- A definitely executed overwrite kills every earlier argument value.
-- A guarded overwrite leaves the unknown no-write branch alive.
theorem overwrite (pre post : List Hook) (b : Bound) (t : String) :
    (pre ++ ⟨"assign",t⟩ :: post).foldl update b =
      post.foldl update (some [t]) := by
  rw [List.foldl_append,List.foldl_cons]
  rfl

theorem optionalUnknown (t : String) :
    update none ⟨"maybe",t⟩ = none := rfl

theorem unknownHook {q : Request} (changed : q.live ≠ q.expected) :
    infer q = none := by simp [infer,changed]

#print axioms overwrite
#print axioms optionalUnknown
#print axioms unknownHook
#print axioms guarded
#print axioms sound
#print axioms lateWrite
end Entry

open Lean Entry
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "entry cases")
  let qs ← IO.ofExcept (fromJson? (α := List Request) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (qs.map infer)).compress
