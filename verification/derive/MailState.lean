import Lean.Data.Json
namespace MailState
-- Each normal read either preserves the cell or replaces it with a lookup result.
-- nil represents both an empty cache and an unsuccessful lookup.
inductive Reach (writes : List String) : String → Prop where
  | initial : Reach writes "nil"
  | keep : Reach writes x → Reach writes x
  | replace : Reach writes x → y ∈ writes → Reach writes y
  | miss : Reach writes x → Reach writes "nil"

def covers (writes decoded : List String) : Bool :=
  decoded.contains "nil" && writes.all decoded.contains

theorem sound (h : covers writes decoded = true) (r : Reach writes x) :
    x ∈ decoded := by
  simp [covers] at h
  induction r with
  | initial | miss => exact h.1
  | keep _ ih => exact ih
  | replace _ m => exact h.2 _ m

theorem necessary (h : ∀ x, Reach writes x → x ∈ decoded) :
    covers writes decoded = true := by
  simp [covers]
  exact ⟨h _ .initial, fun _ m => h _ (.replace .initial m)⟩
end MailState
#print axioms MailState.sound
#print axioms MailState.necessary
open Lean MailState
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok pairs := Json.parse data >>= fromJson? (α := List (List String × List String))
    | throw (IO.userError "invalid certificate")
  IO.println (toJson (pairs.map fun (w,d) => covers w d)).compress
