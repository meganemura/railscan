import IngressCore
namespace RequestValue

-- Abstract Rails values after parameter conversion. No file uploads or
-- arbitrary parser plugins in this profile.
inductive Value where
  | missing | text (s : String) | flag (b : Bool) | integer (i : Int)
  | float (x : Float) | parameters | array (xs : List Value) | foreign

inductive Admitted : Value → Prop
  | missing : Admitted .missing
  | text : Admitted (.text s)
  | flag : Admitted (.flag b)
  | integer : Admitted (.integer i)
  | float : Admitted (.float x)
  | parameters : Admitted .parameters
  | array : (∀ v ∈ xs, Admitted v) → Admitted (.array xs)

def Flat (v : Value) := v = .missing ∨ ∃ s, v = .text s

theorem nested : Admitted (.array [.parameters]) ∧ ¬ Flat (.array [.parameters]) := by
  constructor
  · apply Admitted.array
    simp [Admitted.parameters]
  · simp [Flat]

-- Source 4 is a capture group, source 5 is a converted request value.
def Source (i : Nat) (v : Value) :=
  (i = 4 ∧ Flat v) ∨ (i = 5 ∧ Admitted v)

theorem flow (path : Ingress.Reaches edges Source i v) : Admitted v := by
  induction path with
  | start h =>
    rcases h with ⟨_,rfl|⟨s,rfl⟩⟩|⟨_,ok⟩
    · exact .missing
    · exact .text
    · exact ok
  | step _ _ ih => exact ih

def ready (es : List Ingress.Edge) : Nat → Nat → Bool
  | 0,_ => false
  | d+1,i =>
    let xs := es.filter fun e => e.dst == i
    if i == 4 || i == 5 then xs.isEmpty
    else !xs.isEmpty && xs.all fun e => ready es d e.src

theorem closed {seeded : Nat → Value → Prop}
    (sources : ∀ j x, seeded j x → (j = 4 ∨ j = 5) → Source j x)
    (complete : ∀ j x, seeded j x → ∀ e ∈ edges, e.dst ≠ j)
    (path : Ingress.Reaches edges seeded i v)
    (ok : ready edges fuel i = true) : Admitted v := by
  induction path generalizing fuel with
  | start h =>
    cases fuel with
    | zero => cases ok
    | succ n =>
      have empty := List.filter_eq_nil_iff.mpr (fun e he => by
        simpa using complete _ _ h e he : ∀ e ∈ edges, (e.dst == _) ≠ true)
      simp [ready,empty] at ok
      exact flow (edges:=edges) (.start (sources _ _ h ok))
  | step mem _ ih =>
    cases fuel with
    | zero => cases ok
    | succ n =>
      rw [ready] at ok
      split at ok
      · have h := List.isEmpty_iff.mp ok
        rename_i e _ _ _
        have m : e ∈ edges.filter (fun a => a.dst == e.dst) := List.mem_filter.mpr ⟨mem,by simp⟩
        rw [h] at m
        cases m
      · simp only [Bool.and_eq_true] at ok
        exact ih (List.all_eq_true.mp ok.2 _ (List.mem_filter.mpr ⟨mem,by simp⟩))
#print axioms closed
end RequestValue

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let es ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Ingress.Edge))
  IO.println (Lean.toJson ((es.map (·.dst)).eraseDups.filter (RequestValue.ready es 10))).compress
