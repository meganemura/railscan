import Lean.Data.Json
namespace LobsterLoop
inductive V where
  | nil | yes | text | number | sym | other
  | tuple (fields : List V)
  | array (items : List V)

def rows (shape : List V → Prop) : V → Prop
  | .array xs => ∀ v ∈ xs, ∃ fields, v = .tuple fields ∧ shape fields
  | _ => False

def palette := rows (· = [.number,.sym,.text])
def votes (P : V → Prop) := rows (fun xs => ∃ k, P k ∧ xs = [k,.number])

-- The return on exhaustion is the receiver, not the last yielded value.
inductive Loop (valid : V → Prop) : V → V → Prop where
  | exhausted : Loop valid receiver receiver
  | bare : Loop valid receiver .nil
  | advance : valid next → Loop valid next out → Loop valid old out

theorem bound (typed : valid receiver) (run : Loop valid receiver out) :
    valid out ∨ out = .nil := by
  induction run with
  | exhausted => exact Or.inl typed
  | bare => exact Or.inr rfl
  | advance h _ ih => exact ih h

-- The local counter starts empty. Both title reads must be stable.
inductive Count (P : V → Prop) : List (V × Nat) → Prop where
  | empty : Count P []
  | insert : Count P xs → P key → Count P ((key,1)::xs)
  | increment : Count P (xs ++ [(k,n)] ++ ys) → Count P (xs ++ [(k,n+1)] ++ ys)

theorem keys (run : Count P xs) : ∀ p ∈ xs, P p.1 := by
  induction run with
  | empty => simp
  | insert _ key ih =>
    intro p h
    rcases List.mem_cons.mp h with rfl | m
    · exact key
    · exact ih p m
  | @increment xs k n ys _ ih =>
    simp only [List.mem_append,List.mem_singleton] at *
    intro p h
    rcases h with (l | rfl) | r
    · exact ih p (.inl (.inl l))
    · exact ih (k,n) (.inl (.inr rfl))
    · exact ih p (.inr r)

def pair (p : V × Nat) := V.tuple [p.1,.number]

theorem voteReturn (run : Count P xs) (sorted : List.Perm ys xs)
    (loop : Loop (votes P) (.array (ys.map pair)) out) : votes P out ∨ out = .nil := by
  apply bound _ loop
  intro v m
  obtain ⟨p,h,rfl⟩ := List.mem_map.mp m
  exact ⟨[p.1,.number],rfl,⟨p.1,keys run p (sorted.mem_iff.mp h),rfl⟩⟩

inductive Traffic : V → Prop where
  | early : Traffic .yes
  | novelty : Traffic .nil
  | final : palette v → Loop palette v out → Traffic out

theorem trafficReturn (run : Traffic v) : palette v ∨ v = .yes ∨ v = .nil := by
  cases run with
  | early => exact .inr (.inl rfl)
  | novelty => exact .inr (.inr rfl)
  | final pre loop => exact (bound pre loop).imp_right Or.inr

inductive ThenText : V → Prop where
  | suffix (loop : Loop valid receiver ignored) : ThenText .text

theorem slugReturn (run : ThenText v) : v = .text := by cases run; rfl
#print axioms voteReturn
#print axioms trafficReturn
#print axioms slugReturn
end LobsterLoop

namespace LobsterLoop
inductive Cache where
  | clean | nullable | unknown

def keyBound : Cache → V → Prop
  | .clean, k => k = .text
  | .nullable, k => k = .text ∨ k = .nil
  | .unknown, _ => True

-- A cache may contain unsaved or locally edited records. The DB
-- invariant transfers only over slots known to be synchronized.
inductive Reader : Cache → V → Prop where
  | stored : Reader c .text
  | dirty (h : c = .nullable ∨ c = .unknown) : Reader c .nil
  | unbounded : Reader .unknown k

theorem readerBound (h : Reader c k) : keyBound c k := by
  cases h with
  | stored => cases c <;> simp [keyBound]
  | dirty h => rcases h with rfl | rfl <;> simp [keyBound]
  | unbounded => trivial

inductive Accumulate (c : Cache) : List (V × Nat) → Prop where
  | start : Accumulate c []
  | add : Accumulate c xs → Reader c k → Accumulate c ((k,1)::xs)
  | hit : Accumulate c (xs ++ [(k,n)] ++ ys) → Accumulate c (xs ++ [(k,n+1)] ++ ys)

theorem counts (acc : Accumulate c xs) : Count (keyBound c) xs := by
  induction acc with
  | start => exact .empty
  | add _ r ih => exact .insert ih (readerBound r)
  | hit _ ih => exact .increment ih

#print axioms counts
def voteType : Cache → Option String
  | .clean => some "(::Array[[::String, ::Integer]] | nil)"
  | .nullable => some "(::Array[[::String?, ::Integer]] | nil)"
  | .unknown => none

theorem projected (h : voteType c = some ty) (run : Accumulate c xs)
    (sorted : List.Perm ys xs) (loop : Loop (votes (keyBound c)) (.array (ys.map pair)) out) :
    (ty = "(::Array[[::String, ::Integer]] | nil)" ∧
      (votes (fun x => x = .text) out ∨ out = .nil)) ∨
    (ty = "(::Array[[::String?, ::Integer]] | nil)" ∧
      (votes (fun x => x = .text ∨ x = .nil) out ∨ out = .nil)) := by
  have ok := voteReturn (counts run) sorted loop
  cases c with
  | clean => exact .inl ⟨(Option.some.inj h).symm,ok⟩
  | nullable => exact .inr ⟨(Option.some.inj h).symm,ok⟩
  | unknown => contradiction

example : ¬votes (keyBound .clean) (.array [.tuple [.nil,.number]]) := by
  intro h
  obtain ⟨xs,e,k,p,q⟩ := h (.tuple [.nil,.number]) (by simp)
  simp [keyBound] at p
  subst k
  subst xs
  cases e

#print axioms projected
end LobsterLoop
open LobsterLoop

def main (args : List String) : IO Unit := do
  for (stem,c) in [("clean",Cache.clean),("nullable",.nullable),("unknown",.unknown)] do
    let line := match voteType c with
      | some t => "  def save_suggested_title_for_user!: (::String, ::User) -> " ++ t ++ "\n"
      | none => ""
    let text := "class ::User\nend\nclass ::ApplicationController\n  def set_traffic_style: () -> (::Array[[::Integer, ::Symbol, ::String]] | true | nil)\nend\nclass ::Story\n" ++ line ++ "  def title_as_slug: () -> ::String\nend\n"
    IO.FS.writeFile (args.head! ++ "/" ++ stem ++ ".rbs") text
