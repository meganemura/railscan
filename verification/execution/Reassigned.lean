import More
open Body
namespace Reassigned

theorem readWrite (m : Body.Map) (key : String) (v : V) :
    read (write m key v) key = v := by simp [Body.read,write]

theorem fieldAfterWrite (w : World) (n : Nat) (s : State) (key : String) (v : V) :
    let t := {s with heap := write s.heap key v}
    Allows w (n+1) (.node "field" key []) t (.normal v) t := by
  intro t
  refine ⟨?_,by simp⟩
  change (Outcome.normal (read (write s.heap key v) key),t) = _
  rw [readWrite]
theorem other (m : Body.Map) (key name : String) (h : key ≠ name) :
    (m.filter (fun kv => kv.1 != name)).lookup key = m.lookup key := by
  induction m with
  | nil => rfl
  | cons p ps ih =>
    obtain ⟨k,v⟩ := p
    by_cases eq : k = name
    · subst k; simp [List.lookup,show (key == name) = false by simpa using h,ih]
    · simp [List.lookup,eq,ih]

theorem step {α β : Type} (m : M α) (k : α → M β) (s : State) :
    (m >>= k).run s =
      match m.run s with
      | (.ok x,t) => (k x).run t
      | (.error e,t) => (.error e,t) := by
  change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _
  cases (m.run s) with
  | mk a t => cases a <;> rfl


theorem captured (go : Expr → M V) (name key : String) (x value : V)
    (b : Expr) (s t u : State) (nonempty : name.isEmpty = false)
    (different : key ≠ name)
    (body : (go b).run {s with locals := write s.locals name x} = (.ok value,t))
    (done : (yieldOne go name x b).run s = (.ok (.ok value),u)) :
    read u.locals key = read t.locals key := by
  unfold yieldOne at done
  simp [nonempty] at done
  have g : (get : M State).run s = (.ok s,s) := rfl
  have m (f : State → State) (z : State) : (modify f : M Unit).run z = (.ok (),f z) := rfl
  rw [step,g] at done
  simp only at done
  rw [step,m] at done
  simp only at done
  rw [step,Terminal.captureRun,body] at done
  simp only at done
  rw [step,m] at done
  simp only at done
  cases done
  unfold Body.read
  cases s.locals.lookup name <;> simp [write,List.lookup,show (key == name) = false by simpa using different,other _ _ _ different]

theorem shadow (m saved : Body.Map) (key : String) :
    Body.read (match saved.lookup key with
      | some v => write m key v
      | none => m.filter (fun kv => kv.1 != key)) key = Body.read saved key := by
  cases h : saved.lookup key with
  | some v => simp [Body.read,h,write]
  | none =>
    simp only [Body.read,h]
    induction m with
    | nil => rfl
    | cons p ps ih =>
      obtain ⟨k,v⟩ := p
      by_cases eq : k = key
      · subst k; simp [ih]
      · simp [eq,List.lookup,show (key == k) = false by simpa using Ne.symm eq,ih]
#print axioms fieldAfterWrite
#print axioms captured
#print axioms shadow
end Reassigned
