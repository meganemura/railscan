import CountFailure
import Reassigned
open Body LastEach
namespace CountTail

def increment (key add : String) : Expr :=
  .node "let" key [.node "call" add [.node "get" key [],.node "int" "1" []]]

def actionBody (key add : String) (action : Expr) : Expr :=
  .node "seq" "" [action,increment key add]

theorem addOne (w : World) (n : Nat) (key add : String) (s : State) (j : Int)
    (val : Body.read s.locals key = .num j)
    (plus : ∀ i h, w.send add (.num i) [.num 1] h = some (.ok (.num (i+1)),h)) :
    (eval w (n+3) (increment key add)).run s =
      (.ok (.num (j+1)),{s with locals := write s.locals key (.num (j+1))}) := by
  change (do
    let v ← finish (w.send add (Body.read s.locals key) [.num 1] s.heap)
    modify fun t => {t with locals := write t.locals key v}
    pure v : M V).run s = _
  rw [val,plus]
  rfl

def Frame (key : String) (m : M V) :=
  ∀ s, let p := m.run s
       (Body.read p.2.locals key = Body.read s.locals key) ∧
       (match p.1 with
        | .ok _ | .error (.raised _) | .error .unknown => True
        | _ => False)

theorem restore (key name : String) (h : key ≠ name) (saved m : Body.Map) :
    Body.read (match saved.lookup name with
      | some old => write m name old
      | none => m.filter (·.1 != name)) key = Body.read m key := by
  unfold Body.read
  cases saved.lookup name <;> simp [write,List.lookup,show (key == name) = false by simpa using h,Reassigned.other _ _ _ h]

theorem actionStep (w : World) (n : Nat) (key add name : String) (action : Expr)
    (x : V) (ne : key ≠ name) (named : name.isEmpty = false)
    (plus : ∀ i h, w.send add (.num i) [.num 1] h = some (.ok (.num (i+1)),h))
    (frame : Frame key (eval w (n+3) action)) :
    MayFail (eval w (n+4)) name key (actionBody key add action) x := by
  intro s j init
  let u := {s with locals := write s.locals name x}
  have before : Body.read u.locals key = .num j := by
    rw [← init]
    simp [u,Body.read,write,List.lookup,show (key == name) = false by simpa using ne,Reassigned.other _ _ _ ne]
  have split := TailExit.splitSeq w (n+3) [action] (increment key add)
  simp only [List.cons_append,List.nil_append] at split
  have first : TailExit.sequence (eval w (n+3)) [action] = eval w (n+3) action := by
    simp [TailExit.sequence]
  rw [first] at split
  have g : (get : M State).run s = (.ok s,s) := rfl
  have m (f : State → State) (z : State) : (modify f : M Unit).run z = (.ok (),f z) := rfl
  have runBody := frame u
  cases h : (eval w (n+3) action).run u with
  | mk a t =>
    rw [h] at runBody
    have keep : Body.read t.locals key = .num j := runBody.1.trans before
    unfold yieldOne actionBody
    simp only [named, Bool.false_eq_true, ↓reduceIte, split, step, g, m, Terminal.captureRun]
    unfold u at h
    rw [h]
    cases a with
    | ok v =>
      simp only [addOne w n key add t j keep plus]
      left
      refine ⟨_,_,rfl,?_⟩
      exact (restore key name ne s.locals (write t.locals key (.num (j+1)))).trans (Reassigned.readWrite _ _ _)
    | error err =>
      cases err with
      | raised ex =>
        right; left
        refine ⟨ex,_,rfl,?_⟩
        exact (restore key name ne s.locals t.locals).trans keep
      | unknown => exact .inr (.inr ⟨_,rfl⟩)
      | _ => exact False.elim runBody.2
#print axioms actionStep

theorem callFrame (w : World) (n : Nat) (key site : String) (r : Expr) (args : List Expr)
    (inputs : ∀ s, let p := (Terminal.inputs w n r args).run s
                   Body.read p.2.locals key = Body.read s.locals key ∧
                   (match p.1 with
                    | .ok _ | .error (.raised _) | .error .unknown => True
                    | _ => False)) :
    Frame key (eval w (n+1) (.node "call" site (r::args))) := by
  intro s
  have eq : eval w (n+1) (.node "call" site (r::args)) =
      (Terminal.inputs w n r args >>= fun p => invoke w site p.1 p.2) := by
    change (do
      let recv ← eval w n r
      let argv ← args.mapM (eval w n)
      invoke w site recv argv : M V) = _
    simp [Terminal.inputs,bind_assoc]
  rw [eq,step]
  have pre := inputs s
  cases h : (Terminal.inputs w n r args).run s with
  | mk a t =>
    rw [h] at pre
    cases a with
    | error e => cases e <;> exact ⟨pre.1,pre.2⟩
    | ok p =>
      change (let q := (finish (w.send site p.1 p.2 t.heap)).run t
              Body.read q.2.locals key = Body.read s.locals key ∧ (match q.1 with | .ok _ | .error (.raised _) | .error .unknown => True | _ => False))
      cases w.send site p.1 p.2 t.heap with
      | none => exact ⟨pre.1,True.intro⟩
      | some z =>
        obtain ⟨o,hp⟩ := z
        cases o <;> exact ⟨pre.1,True.intro⟩
#print axioms callFrame

theorem callStep (w : World) (n : Nat) (key add name site : String) (r : Expr)
    (args : List Expr) (x : V) (ne : key ≠ name) (named : name.isEmpty = false)
    (plus : ∀ i h, w.send add (.num i) [.num 1] h = some (.ok (.num (i+1)),h))
    (inputs : ∀ s, let p := (Terminal.inputs w (n+2) r args).run s
                   Body.read p.2.locals key = Body.read s.locals key ∧
                   (match p.1 with
                    | .ok _ | .error (.raised _) | .error .unknown => True
                    | _ => False)) :
    MayFail (eval w (n+4)) name key
      (actionBody key add (.node "call" site (r::args))) x :=
  actionStep w n key add name _ x ne named plus (callFrame w (n+2) key site r args inputs)
#print axioms callStep
end CountTail
