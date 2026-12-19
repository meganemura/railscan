import Rename
namespace Flow

def ranks (token other : Bool) : Table := fun s v =>
  if (if v then other else token) then s.val + 1 else 0

def normal : Input := [(true,false)]
def foreign : Input := [(true,true)]
theorem ok : Unique normal (ranks true false) := by decide +kernel
example : Valid foreign (ranks false true) := by decide +kernel
example : ¬ Unique foreign (ranks false true) := by decide +kernel
example : Valid (normal ++ foreign) (ranks true true) := by decide +kernel
example : ¬ Unique (normal ++ foreign) (ranks true true) := by decide +kernel
example : ¬ Unique (foreign ++ normal) (ranks true true) := by decide +kernel
example : ¬ Valid normal (ranks true true) := by decide +kernel
example : ¬ Valid [] (ranks true false) := by decide +kernel
example : ¬ Unique [] (ranks false false) := by decide +kernel

-- The foreign value reaches stamp but cannot reach visit.
def split : Input := [(false,true), (true,false)]
def correlated : Table := fun s v =>
  if v then (if s = carry false then 1 else 0) else s.val + 1
theorem tight : Valid split correlated := by decide +kernel
example : ¬ Valid split (ranks true true) := by decide +kernel
example : ¬ Call split visit true :=
  fun h => (exactTable tight _ _ |>.mpr h) rfl
example : ¬ Unique split correlated := external (a := false) (by decide)

def token : Site := ⟨[("stamp", some 1)], [("mark", some 1)], "stamp", true⟩
def good : Fin 1 → Site := fun _ => token
theorem renameOK : Safe 1 "stamp" "mark" good := by decide +kernel
example {a v} (h : Call normal (carry a) v) :
    old token = some 1 ∧ new "mark" token = some 1 :=
  stamp ok renameOK (fun _ _ => 0) (fun _ => rfl) h

-- A singleton wins, the new name already exists, an unaffected
-- destination send becomes captured, or a target reference was missed.
example : ¬ Safe 1 "stamp" "mark" (fun _ : Fin 1 =>
    { token with before := ("stamp", some 2) :: token.before }) := by decide +kernel
example : ¬ Safe 1 "stamp" "mark" (fun _ : Fin 1 =>
    { token with before := ("mark", some 2) :: token.before }) := by decide +kernel
example : ¬ Safe 1 "stamp" "mark" (fun i : Fin 2 =>
    if i = 0 then token else {token with name := "mark", edited := false}) := by decide +kernel
example : ¬ Safe 1 "stamp" "mark" (fun i : Fin 2 =>
    if i = 0 then token else {token with edited := false}) := by decide +kernel
end Flow
