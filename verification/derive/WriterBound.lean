namespace WriterBound
inductive Tag where
  | str | absent | comment | story | domain | time | zoned
deriving DecidableEq
inductive Body where
  | plain (t : Tag)
  | write (rhs : Tag) (setterResult : Tag)
  | choice (l r : Body)
  | raises
open Body Tag

inductive Normal : Body → Tag → Prop where
  | plain : Normal (.plain t) t
  | written : Normal (.write rhs result) rhs
  | left : Normal l t → Normal (.choice l r) t
  | right : Normal r t → Normal (.choice l r) t

def bound : Body → List Tag
  | .plain t | .write t _ => [t]
  | .choice l r => bound l ++ bound r
  | .raises => []

theorem sound (h : Normal b t) : t ∈ bound b := by
  induction h with
  | plain | written => simp [bound]
  | left _ ih => exact List.mem_append_left _ ih
  | right _ ih => exact List.mem_append_right _ ih

def invoke (direct : Bool) (arg ret : Tag) := if direct then arg else ret
theorem caller (h : Normal b t) (arg : Tag) (d : Bool) :
    invoke d arg t ∈ (if d then [arg] else bound b) := by
  cases d
  · exact sound h
  · simp [invoke]

def link (x : Tag) := choice (plain absent)
  (choice (write comment x) (choice (write absent x) (write story x)))
def origin (x : Tag) := choice (plain absent) (write domain x)
theorem independent (x y : Tag) :
    bound (link x) = bound (link y) ∧ bound (origin x) = bound (origin y) := by
  constructor <;> rfl
example : Normal (link absent) comment ∧ invoke true str comment ≠ comment :=
  ⟨.right (.left .written),by decide⟩

def spelling : Tag → String
  | str => "::String"
  | absent => "nil"
  | comment => "::Comment"
  | story => "::Story"
  | domain => "::Domain"
  | time => "::Time"
  | zoned => "::ActiveSupport::TimeWithZone"
def casesBySlot : List (Nat × Body) :=
  [(584,plain str),(691,link absent),(795,origin absent),
   (896,choice (write time absent) (write zoned absent)),
   (990,choice (plain str) (plain absent))]
end WriterBound
#print axioms WriterBound.caller
#print axioms WriterBound.independent
open WriterBound
def main : IO Unit := do
  for (slot,b) in casesBySlot do
    IO.println (toString slot ++ "=" ++ String.intercalate " | " ((bound b).eraseDups.map spelling))
