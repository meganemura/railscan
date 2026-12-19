import EditCore
open Body Terminal EditTxn
namespace ScopedTxn

def generic (k slot : String) (b : Expr) :=
  Expr.node "seq" "" [.node "sendBlock" k [.node "self" "" [],
    .node "bind" "" [.node "slot" slot []],b]]

def oracle : World where
  self := .obj 0
  send _ _ _ h := some (.ok (.array [.null]),h)
  permits := fun _ _ => true
  standardError := fun _ => some true
  rollback := fun _ => some true

def failure := Expr.node "raise" "raise" [.node "self" "" []]

theorem mismatch :
    Allows oracle 8 (generic "transaction" "local" failure) {} (.raised (.obj 0)) {} ∧
    Allows oracle 8 (txn "transaction" failure) {} (.normal .null) {} :=
  ⟨⟨rfl,by simp⟩,⟨rfl,by simp⟩⟩

def hide (slot : String) (s : State) :=
  {s with locals := s.locals.filter (fun (p : String × V) => p.1 != slot)}

def restore (slot : String) (s t : State) :=
  {t with locals := s.locals.filter (fun (p : String × V) => p.1 == slot) ++
      t.locals.filter (fun (p : String × V) => p.1 != slot)}

-- Independent specialization. No claim of equivalence to generic sendBlock.
def execute (w : World) (fuel : Nat) (slot k : String) (b : Expr) (s : State) :=
  let (o,t) := Body.run w fuel (txn k b) (hide slot s)
  (o,restore slot s t)

theorem restoration (slot s t) :
    (restore slot s t).heap = t.heap ∧
    (restore slot s t).locals.filter (fun (p : String × V) => p.1 == slot) =
      s.locals.filter (fun (p : String × V) => p.1 == slot) := by
  simp [restore,List.filter_filter,bne_iff_ne,BEq.beq, Bool.and_self]

def test (b : Expr) :=
  match Prefix.separate b with
  | some (xs,.node "call" k [r,x]) =>
    xs.all (plain 32) && xs.all (Prefix.stablePrefix 32) &&
    plain 32 (.node "call" k [r,x]) && Choice.guardOK 32 r && Choice.guardOK 32 x &&
    (k.splitOn ":")[3]? == some "update!"
  | _ => false

def Update (w : World) (b : Expr) :=
  ∀ xs k r x, Prefix.separate b = some (xs,.node "call" k [r,x]) →
    ∀ recv args h v t, w.send k recv args h = some (.ok v,t) → v = .bool true ∨ v = .null

theorem checked (ready : test b = true) (api : Update w b)
    (run : execute w fuel slot tx b s = (.normal v,t)) : v = .bool true ∨ v = .null := by
  unfold execute at run
  cases eq : Body.run w fuel (txn tx b) (hide slot s) with
  | mk o u =>
    rw [eq] at run
    cases run
    have normal : Allows w fuel (txn tx b) (hide slot s) (.normal v) u := ⟨eq,by simp⟩
    unfold test at ready
    split at ready
    · rename_i xs k r x sep
      specialize api xs k r x sep
      rw [Prefix.recover sep] at normal
      simp only [Bool.and_eq_true] at ready
      obtain ⟨⟨⟨⟨⟨pre,stable⟩,last⟩,recv⟩,arg⟩,_⟩ := ready
      rcases exits (sequence pre last) normal with h|⟨_,h⟩
      · exact .inr h
      obtain ⟨_,_,_,_,done⟩ := Prefix.tail
        (fun y hy => Prefix.stable _ _ (List.all_eq_true.mp stable y hy)) h
      obtain ⟨rv,av,prior,sent⟩ := terminal (noReturn (Choice.guardSound _ _ recv)
        (args:=[x]) (by simpa using Choice.guardSound _ _ arg)) done
      exact api rv av prior _ _ sent
    · contradiction

def selected : Expr → Bool
  | .node "seq" "" [.node "sendBlock" k [.node "self" "" [],
      .node "bind" "" [.node "slot" _ []],b]] =>
    (k.splitOn ":")[3]? == some "transaction" && test b
  | _ => false
#print axioms mismatch
#print axioms restoration
#print axioms checked
end ScopedTxn

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Choice.Entry))
  IO.println (Lean.toJson ((rows.filter fun r => ScopedTxn.selected r.expr).map (·.line))).compress
