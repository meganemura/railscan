import Std

namespace Sigfactory.ModelFind

/-! `find` on a model class whose key is one column.

`findWithIds` follows `ActiveRecord::FinderMethods#find_with_ids`: the ids
are the values handed over, or the first one when it is a list; nil and
repeated ids are dropped; no id left raises, one id gives its record, and
more give a list. Only a list as the first value makes one id a list. -/

/-- One value handed to `find`: nil, or an id. A list is a form of the
call, not a value. -/
abbrev Value := Option Nat

inductive Call where
  /-- `find(v)`, where `v` is not a list. -/
  | one (v : Value)
  /-- `find([v, ...])`. -/
  | list (vs : List Value)
  /-- `find(v, w, ...)`, where none is a list. -/
  | many (v w : Value) (rest : List Value)

inductive Result where
  | record (id : Nat)
  | records (ids : List Nat)
  | raised
  deriving DecidableEq

/-- `ids.compact.uniq`. -/
def asked (vs : List Value) : List Nat := (vs.filterMap id).eraseDups

/-- `find_one` and `find_some` on a table that holds `rows`: a record for
each id asked for, or it raises. -/
def fetched (rows ids : List Nat) : Result :=
  if ids.all rows.contains then .records ids else .raised

/-- `find(v)`: no id left raises, and one id gives its record. -/
def findOne (rows : List Nat) (v : Value) : Result :=
  match asked [v] with
  | [i] => if rows.contains i then .record i else .raised
  | _ => .raised

/-- `find([v, ...])`: an empty list gives an empty list before anything is
dropped, and one id left still gives a list. -/
def findList (rows : List Nat) : List Value → Result
  | [] => .records []
  | v :: vs => match asked (v :: vs) with
    | [] => .raised
    | ids => fetched rows ids

/-- `find(v, w, ...)`: one id left gives its record, not a list of one. -/
def findMany (rows : List Nat) (v w : Value) (rest : List Value) : Result :=
  match asked (v :: w :: rest) with
  | [] => .raised
  | [i] => if rows.contains i then .record i else .raised
  | ids => fetched rows ids

def findWithIds (rows : List Nat) : Call → Result
  | .one v => findOne rows v
  | .list vs => findList rows vs
  | .many v w rest => findMany rows v w rest

/-- What a call that does not raise gives: one record, a list of records,
or nothing (nil). -/
inductive Shape where
  | record | records | absent
  deriving DecidableEq

def shape : Result → Option Shape
  | .record _ => some .record
  | .records _ => some .records
  | .raised => none

theorem one_gives_a_record (rows : List Nat) (v : Value) (s : Shape)
    (h : shape (findWithIds rows (.one v)) = some s) : s = .record := by
  simp only [findWithIds, findOne] at h
  split at h
  · split at h <;> simp [shape] at h
    exact h.symm
  · simp [shape] at h

theorem list_gives_records (rows : List Nat) (vs : List Value) (s : Shape)
    (h : shape (findWithIds rows (.list vs)) = some s) : s = .records := by
  cases vs with
  | nil => simp [findWithIds, findList, shape] at h; exact h.symm
  | cons v vs =>
    simp only [findWithIds, findList] at h
    split at h
    · simp [shape] at h
    · unfold fetched at h
      split at h <;> simp [shape] at h
      exact h.symm

/-- Two values can be one id: the second is the same id, or nil. Then the
result is the record, not a list of one. -/
theorem many_can_give_a_record :
    findWithIds [1] (.many (some 1) (some 1) []) = .record 1 ∧
    findWithIds [1] (.many (some 1) none []) = .record 1 := by decide

theorem many_can_give_records :
    findWithIds [1, 2] (.many (some 1) (some 2) []) = .records [1, 2] := by decide

theorem many_gives_a_record_or_records (rows : List Nat) (v w : Value) (rest : List Value) (s : Shape)
    (h : shape (findWithIds rows (.many v w rest)) = some s) : s = .record ∨ s = .records := by
  simp only [findWithIds, findMany] at h
  split at h
  · simp [shape] at h
  · split at h <;> simp [shape] at h
    exact Or.inl h.symm
  · unfold fetched at h
    split at h <;> simp [shape] at h
    exact Or.inr h.symm

/-- A record that `find` gives is a row of the table. -/
theorem a_record_is_a_row (rows : List Nat) (c : Call) (i : Nat)
    (h : findWithIds rows c = .record i) : i ∈ rows := by
  cases c with
  | one v =>
    simp only [findWithIds, findOne] at h
    split at h
    · split at h
      · rename_i hc; injection h with h; subst h; simpa using hc
      · cases h
    · cases h
  | list vs =>
    cases vs with
    | nil => simp [findWithIds, findList] at h
    | cons v vs =>
      simp only [findWithIds, findList] at h
      split at h
      · cases h
      · unfold fetched at h; split at h <;> cases h
  | many v w rest =>
    simp only [findWithIds, findMany] at h
    split at h
    · cases h
    · split at h
      · rename_i hc; injection h with h; subst h; simpa using hc
      · cases h
    · unfold fetched at h; split at h <;> cases h

/-- With a block and no value, `find` is Enumerable's over the records. -/
def findBlock (rows : List Nat) (keep : Nat → Bool) : Option Nat := rows.find? keep

theorem a_block_result_is_a_row (rows : List Nat) (keep : Nat → Bool) (i : Nat)
    (h : findBlock rows keep = some i) : i ∈ rows := List.mem_of_find?_eq_some h

/-! The written overloads, for every application. -/

/-- The forms of a call that the signature tells apart. `raw` is a value
read from the request's parameters: one value that is not a list, or a list. -/
inductive Form where
  | one | list | many | block | raw
  deriving DecidableEq

/-- What each form can give when it does not raise. -/
def shapes : Form → List Shape
  | .one => [.record]
  | .list => [.records]
  | .many => [.record, .records]
  | .block => [.record, .absent]
  | .raw => [.record, .records]

theorem raw_is_one_or_list : shapes .raw = shapes .one ++ shapes .list := rfl

def Call.form : Call → Form
  | .one _ => .one
  | .list _ => .list
  | .many _ _ _ => .many

/-- `shapes` is not wider than the model: whatever a call gives is a shape
of its form, on every table. -/
theorem a_result_is_a_shape_of_its_form (rows : List Nat) (c : Call) (s : Shape)
    (h : shape (findWithIds rows c) = some s) : s ∈ shapes c.form := by
  cases c with
  | one v =>
    have := one_gives_a_record rows v s h
    subst this; simp [Call.form, shapes]
  | list vs =>
    have := list_gives_records rows vs s h
    subst this; simp [Call.form, shapes]
  | many v w rest =>
    rcases many_gives_a_record_or_records rows v w rest s h with h | h <;>
      subst h <;> simp [Call.form, shapes]

/-- `shapes` is not narrower than the model: some call of each form gives
each shape of it. -/
theorem every_shape_is_given :
    shape (findWithIds [1] (.one (some 1))) = some .record ∧
    shape (findWithIds [1] (.list [some 1])) = some .records ∧
    shape (findWithIds [1] (.many (some 1) (some 1) [])) = some .record ∧
    shape (findWithIds [1, 2] (.many (some 1) (some 2) [])) = some .records ∧
    (findBlock [1] (fun _ => true)).isSome = true ∧
    (findBlock [1] (fun _ => false)).isSome = false := by decide

/-- One overload as the written RBS holds it: the kind of each positional
parameter (`id`, `ids`, `raw`), whether more of the last may follow,
whether it takes a block, and the kinds of its result (`record`,
`records`, `nil`). -/
structure Overload where
  params : List String
  rest : Bool
  block : Bool
  returns : List String

def form? (o : Overload) : Option Form :=
  match o.params, o.rest, o.block with
  | ["id"], false, false => some .one
  | ["ids"], false, false => some .list
  | ["id", "id"], true, false => some .many
  | [], false, true => some .block
  | ["raw"], false, false => some .raw
  | _, _, _ => none

def kind : Shape → String
  | .record => "record"
  | .records => "records"
  | .absent => "nil"

/-- The checker of the written overloads of one model: each is a form the
contract knows, its result names every shape of that form and nothing
else, and the four forms of a call with plain values are all there. -/
def accepts (written : List Overload) : Bool :=
  written.all (fun o => match form? o with
    | none => false
    | some f => (shapes f).all (fun s => o.returns.contains (kind s)) &&
        o.returns.all (fun r => (shapes f).any (fun s => kind s == r))) &&
  [Form.one, .list, .many, .block].all (fun f => written.any (fun o => form? o == some f))

/-- An accepted overload is not narrower than what its form can give. -/
theorem accepted_covers (written : List Overload) (h : accepts written = true)
    (o : Overload) (ho : o ∈ written) (f : Form) (hf : form? o = some f)
    (s : Shape) (hs : s ∈ shapes f) : kind s ∈ o.returns := by
  simp only [accepts, Bool.and_eq_true, List.all_eq_true] at h
  have := h.1 o ho
  simp only [hf, Bool.and_eq_true, List.all_eq_true] at this
  simpa using this.1 s hs

/-- An accepted overload is not wider than what its form can give. -/
theorem accepted_exact (written : List Overload) (h : accepts written = true)
    (o : Overload) (ho : o ∈ written) (f : Form) (hf : form? o = some f)
    (r : String) (hr : r ∈ o.returns) : ∃ s, s ∈ shapes f ∧ kind s = r := by
  simp only [accepts, Bool.and_eq_true, List.all_eq_true] at h
  have := h.1 o ho
  simp only [hf, Bool.and_eq_true, List.all_eq_true, List.any_eq_true] at this
  obtain ⟨s, hs, heq⟩ := this.2 r hr
  exact ⟨s, hs, by simpa using heq⟩

def describe : Result → String
  | .record _ => "record"
  | .records ids => s!"records {ids.length}"
  | .raised => "raised"

end Sigfactory.ModelFind

open Sigfactory.ModelFind

/-- The cases the conformance runs on a table with the rows 1 and 2: 3 is
an id with no row. -/
def main : IO Unit := do
  let rows := [1, 2]
  let cases : List (String × Call) := [
    ("one present", .one (some 1)), ("one missing", .one (some 3)), ("one nil", .one none),
    ("list empty", .list []), ("list present", .list [some 1, some 2]),
    ("list single", .list [some 1]), ("list repeated", .list [some 1, some 1]),
    ("list padded", .list [some 1, none]), ("list missing", .list [some 1, some 3]),
    ("list nils", .list [none]),
    ("many present", .many (some 1) (some 2) []), ("many repeated", .many (some 1) (some 1) []),
    ("many padded", .many (some 1) none []), ("many missing", .many (some 1) (some 3) []),
    ("many nils", .many none none [])]
  for (name, call) in cases do
    IO.println s!"{name} {describe (findWithIds rows call)}"
  IO.println s!"block kept {if (findBlock rows (· == 2)).isSome then "record" else "nil"}"
  IO.println s!"block none {if (findBlock rows (· == 3)).isSome then "record" else "nil"}"
