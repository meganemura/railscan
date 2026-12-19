import PrefixCore
open Body Terminal
namespace Negotiation

def Good {α : Type} (P : α → Prop) (m : M α) :=
  Clean m ∧ ∀ s a t, m.run s = (.ok a,t) → P a

theorem next {α β : Type} {P : α → Prop} {Q : β → Prop} {m : M α} {k : α → M β}
    (a : Good P m) (b : ∀ x, P x → Good Q (k x)) : Good Q (m >>= k) := by
  constructor
  all_goals
    intro s v t h
    change (ExceptT.bindCont k (m.run s).1).run (m.run s).2 = _ at h
    cases eq : m.run s with
    | mk r u =>
      rw [eq] at h
      cases r with
      | error e => cases e <;> cases h <;> exact a.1 s _ u eq
      | ok x =>
        have g := b x (a.2 s x u eq)
        first | exact g.1 u v t h | exact g.2 u v t h

theorem done {α : Type} {P : α → Prop} {x : α} (h : P x) : Good P (pure x) := by
  refine ⟨pureClean _,?_⟩
  intro s a t eq
  change (Except.ok x,s) = (Except.ok a,t) at eq
  cases eq
  exact h

def keeps {α : Type} (P : α → Prop) : ForInStep α → Prop
  | .done a | .yield a => P a

theorem loop {α β : Type} {P : β → Prop} {xs : List α} {start : β}
    {f : α → β → M (ForInStep β)} (init : P start)
    (stepOK : ∀ x acc, P acc → Good (keeps P) (f x acc)) : Good P (forIn xs start f) := by
  induction xs generalizing start with
  | nil => rw [List.forIn_nil]; exact done init
  | cons x xs ih =>
    rw [List.forIn_cons]
    apply next (stepOK x _ init)
    intro z h
    cases z with
    | done => exact done h
    | yield => exact ih h

def regular : Except Exit V → Prop
  | .error (.ret _) | .error (.brk _) => False
  | _ => True

theorem block (w : World) (n : Nat) (k name : String) (b : Expr) (P : V → Prop)
    (callback : ∀ x, Good regular (yieldOne (eval w (n+1)) name x b))
    (api : ∀ vs, Good P (invoke w ("done:" ++ k) w.self [.array vs])) :
    Good P (eval w (n+2) (.node "sendBlock" k [.node "self" "" [],.node "bind" name [],b])) := by
  rw [eval]
  simp only [show eval w (n+1) (.node "self" "" []) = pure w.self from rfl,
    List.mapM_nil,pure_bind,show ("sendBlock" == "safeBlock") = false from rfl,
    Bool.false_and,Bool.false_eq_true,ite_false]
  split
  · apply next (P := fun _ => True) ⟨invokeClean _ _ _ _,by intros; trivial⟩
    intro a _
    cases a <;> try exact ⟨(by intro s v t h; cases h),(by intro s v t h; cases h)⟩
    apply next (P := fun (p : Option V × List V) => p.1 = none)
    · apply loop
      · rfl
      intro x acc _
      apply next (P := fun _ => True) ⟨(by intro s v t h; cases h),by intros; trivial⟩
      intro s _
      apply next (P := fun _ => True) ⟨(by intro s v t h; cases h),by intros; trivial⟩
      intro _ _
      apply next (callback x)
      intro z hz
      apply next (P := fun _ => True) ⟨(by intro s v t h; cases h),by intros; trivial⟩
      intro _ _
      cases z with
      | ok => apply done; rfl
      | error e => cases e <;> first | exact False.elim hz | exact ⟨(by intro s v t h; cases h),(by intro s v t h; cases h)⟩
    · rintro ⟨opt,vs⟩ h
      change opt = none at h
      subst opt
      exact api _
  · exact ⟨(by intro s v t h; cases h),(by intro s v t h; cases h)⟩
#print axioms block

open Choice

def types : String → List Atom
  | "nil" => [.null]
  | "::Integer?" => [.integer,.null]
  | "::Integer | true" => [.integer,.yes]
  | "true | ::String" => [.yes,.text]
  | "::Integer | ::String | true" => [.integer,.text,.yes]
  | t => decode t

def armType (name : String) : Expr → List Atom
  | .node "call" _ [.node "get" x []] => if x == name then [.null] else []
  | .node "sendBlock" _ [.node "get" x [],.node "bind" "" [],
      .node "seq" "" [.node "call" key (.node "self" "" [] :: _)]] =>
    if x == name && ["head","redirect_to","render"].contains ((key.splitOn ":")[3]?.getD "")
    then result key else []
  | _ => []

def shape (key name : String) (arms : List Expr) :=
  Expr.node "sendBlock" key [.node "self" "" [],.node "bind" name [],.node "seq" "" arms]

def accepts (ty : String) (e : Expr) :=
  match Prefix.separate e with
  | some (xs,.node "sendBlock" key [.node "self" "" [],.node "bind" name [],.node "seq" "" arms]) =>
    xs.all (Prefix.stablePrefix 32) && (key.splitOn ":")[3]? == some "respond_to" &&
    !arms.isEmpty && arms.all fun a =>
      !(armType name a).isEmpty && (armType name a).all (types ty).contains
  | _ => false

-- The dispatch oracle must implement negotiated selection, including
-- deferred execution of the chosen handler. Registration alone is insufficient.
def Contract (w : World) (member : Member) (key name : String) (arms : List Expr) :=
  (∀ n x, Good regular (yieldOne (eval w (n+1)) name x (.node "seq" "" arms))) ∧
  ∀ vs, Good (fun v => ∀ heap, ∃ a ∈ arms, admits member heap v (armType name a))
    (invoke w ("done:" ++ key) w.self [.array vs])

theorem checked (ok : accepts ty e = true)
    (api : ∀ xs k name arms, Prefix.separate e = some (xs,shape k name arms) →
      Contract w member k name arms)
    (normal : Allows w fuel e s (.normal v) post) :
    admits member post.heap v (types ty) := by
  unfold accepts at ok
  split at ok
  · rename_i xs k name arms eq
    have contract := api xs k name arms eq
    rw [Prefix.recover eq] at normal
    simp only [Bool.and_eq_true] at ok
    obtain ⟨n,mid,_,_,h⟩ :=
      Prefix.tail (fun x hx => Prefix.stable _ _ (List.all_eq_true.mp ok.1.1.1 x hx)) normal
    have r := h.1
    match fuel with
    | 0 | 1 | 2 => cases r
    | m+3 =>
      have g := block w m k name (.node "seq" "" arms) _ (contract.1 m) contract.2
      change outcome ((eval w (m+2) (shape k name arms)).run mid) = _ at r
      cases hr : (eval w (m+2) (shape k name arms)).run mid with
      | mk z t =>
        rw [hr] at r
        cases z with
        | error ex =>
          cases ex <;> cases r
          exact False.elim (g.1 mid _ _ hr)
        | ok y =>
          cases r
          obtain ⟨a,ha,u,hu,mem⟩ := g.2 mid _ _ hr t.heap
          have both := List.all_eq_true.mp ok.2 a ha
          simp only [Bool.and_eq_true] at both
          have sub := both.2
          exact ⟨u,by simpa using List.all_eq_true.mp sub u hu,mem⟩
  · contradiction
#print axioms checked

-- A selected format without a handler contributes nil. Otherwise demand
-- the actual execution of the registered handler, not its annotated type.
inductive Selected (w : World) (name : String) : Expr → V → Prop
  | bare : Selected w name (.node "call" k [.node "get" name []]) .null
  | handler {body : Expr} :
      Allows w n body s (.normal v) t →
      Selected w name (.node "sendBlock" k [.node "get" name [],.node "bind" "" [],body]) v

def handlerOK (name : String) (a : Expr) :=
  match a with
  | .node "call" _ [.node "get" _ []] => true
  | .node "sendBlock" _ [_,_,body] => Choice.accepts (armType name a) body
  | _ => false

def Dispatch (w : World) (m : Member) (a : Expr) :=
  ∀ k x body, a = .node "sendBlock" k [x,.node "bind" "" [],body] →
    ∀ heap, premise w (fun _ => m heap) body

theorem selectedArm (pick : Selected w name a v)
    (check : handlerOK name a = true) (calls : Dispatch w member a) (heap : Map) :
    admits member heap v (armType name a) := by
  cases pick with
  | bare => exact ⟨.null,by simp [armType],rfl⟩
  | handler run =>
    obtain ⟨atom,mem,h⟩ := Choice.arm check (calls _ _ _ rfl heap) run
    exact ⟨atom,mem,by cases atom <;> exact h⟩

theorem fromExecution
    (callback : ∀ n x, Good regular (yieldOne (eval w (n+1)) name x (.node "seq" "" arms)))
    (dispatch : ∀ a ∈ arms, Dispatch w member a)
    (handlers : arms.all (handlerOK name) = true)
    (selection : ∀ vs s v t, (invoke w ("done:" ++ key) w.self [.array vs]).run s = (.ok v,t) →
      ∃ a ∈ arms, Selected w name a v) :
    Contract w member key name arms := by
  refine ⟨callback,fun vs => ⟨invokeClean _ _ _ _,?_⟩⟩
  intro s v t h heap
  obtain ⟨a,ha,pick⟩ := selection vs s v t h
  exact ⟨a,ha,selectedArm pick (List.all_eq_true.mp handlers _ ha) (dispatch _ ha) heap⟩
#print axioms fromExecution

def stronger (ty : String) (e : Expr) :=
  accepts ty e && match Prefix.separate e with
  | some (_, .node "sendBlock" _ [_,.node "bind" name [],.node "seq" "" arms]) =>
    arms.all (handlerOK name)
  | _ => false

theorem verified (ok : stronger ty e = true)
    (api : ∀ xs k name arms, Prefix.separate e = some (xs,shape k name arms) →
      (∀ n x, Good regular (yieldOne (eval w (n+1)) name x (.node "seq" "" arms))) ∧
      (∀ a ∈ arms, Dispatch w member a) ∧
      (∀ vs s v t, (invoke w ("done:" ++ k) w.self [.array vs]).run s = (.ok v,t) →
        ∃ a ∈ arms, Selected w name a v))
    (normal : Allows w fuel e s (.normal v) post) :
    admits member post.heap v (types ty) := by
  simp only [stronger,Bool.and_eq_true] at ok
  refine checked ok.1 ?_ normal
  intro xs k name arms eq
  obtain ⟨cb,dispatch,sel⟩ := api xs k name arms eq
  apply fromExecution cb dispatch _ sel
  have h := ok.2
  rw [eq] at h
  exact h
#print axioms verified

end Negotiation

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Choice.Entry))
  let kept := rows.filter fun r => Negotiation.stronger r.ty r.expr
  for r in kept do
    if Negotiation.accepts "bool" r.expr then throw (IO.userError "wrong RBS accepted")
  IO.println (Lean.toJson (kept.map (·.line))).compress
