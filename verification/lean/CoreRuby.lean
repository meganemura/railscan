/-!
Core Ruby operational semantics and instance-variable soundness proof.

Responsibility: define the Core Ruby AST, analysis-independent big-step
operational semantics (`Eval`) with transitive ancestor lookup (`AncTrans`),
mixins, singleton method definitions and singleton dispatch (`Eval.singletonCall`),
constant aliases, and method aliases; define the decidable reachability and
subclass-closure check (`Program.reachClosed`) and the reachability-filtered
instance-variable type rule (`inferIvarType`); and prove `inferIvarType_sound`
over all objects whose class has `c` as a transitive ancestor (including
subclasses and includers), with no `sorry` and only standard Lean axioms.

Boundary: pure Lean 4; does not parse Ruby or call Steep. The expression-type
hypothesis `exprTy` is parameterized by `ExprTySound`.
-/

namespace Sigfactory.CoreRuby

abbrev ClassId := String
abbrev IvarName := String
abbrev MethodName := String
abbrev ObjId := Nat

/-- Reachability relation:
- `reach c owner = true`: `owner` can be an ancestor of `c` or of any
  subclass/includer of `c` (so writes in `owner` are counted).
- `sub c k = true`: `k` can have `c` as a transitive ancestor (so instances of
  `k` can run `c`'s methods and are covered by `IvarInv`). -/
abbrev Reach := ClassId → ClassId → Bool

/-- Abstract types in the core language. -/
inductive Ty where
  | int
  | str
  | nil
  | bool
  | sym
  | named (c : ClassId)
  | untyped
  deriving DecidableEq, Repr

/-- Runtime values in the core language. -/
inductive Val where
  | int (n : Int)
  | str (s : String)
  | nil
  | bool (b : Bool)
  | sym (s : String)
  | obj (id : ObjId) (klass : ClassId)
  deriving DecidableEq, Repr

/-- Evaluation outcome (P1): either a normal value `.val v` or uncatchable
`.exhausted` for havoc, unmodeled builtins/Prism nodes, or depth/fuel limits.
Core Ruby never synthesizes a Ruby exception that MRI does not raise. -/
inductive Outcome where
  | val (v : Val)
  | exhausted
  deriving DecidableEq, Repr

/-- A runtime value belongs to a single abstract type. -/
def Val.hasTy : Val → Ty → Prop
  | _, .untyped => True
  | .int _, .int => True
  | .str _, .str => True
  | .nil, .nil => True
  | .bool _, .bool => True
  | .sym _, .sym => True
  | .obj _ c, .named c' => c = c'
  | _, _ => False

/-- A runtime value belongs to a union of abstract types. -/
def Val.inUnion (v : Val) (ts : List Ty) : Prop :=
  ∃ t ∈ ts, v.hasTy t

/-- Core Ruby expressions. -/
inductive Expr where
  | lit (t : Ty)
  | ivarRead (name : IvarName)
  | ivarWrite (name : IvarName) (rhs : Expr)
  | seq (first second : Expr)
  | branch (cond thenBranch elseBranch : Expr)
  | loop (cond body : Expr)
  | call (recv : Option Expr) (name : MethodName) (args : List Expr) (blk : Option Expr)
  | mixin (host : ClassId) (mod : ClassId)
  | singletonDef (target : ClassId) (name : MethodName) (body : Expr)
  | singletonCall (target : ClassId) (name : MethodName) (args : List Expr)
  | constAlias (name : ClassId) (target : ClassId)
  | aliasMethod (target : ClassId) (newName : MethodName) (oldName : MethodName)
  | havoc (reason : String)
  deriving Repr

structure MethodDef where
  name : MethodName
  body : Expr
  deriving Repr

structure ClassDef where
  name : ClassId
  superclass : Option ClassId
  methods : List MethodDef
  deriving Repr

structure Program where
  classes : List ClassDef
  topLevel : List Expr
  deriving Repr

/-- An object on the heap has a class and an instance-variable table. -/
structure Obj where
  klass : ClassId
  ivars : IvarName → Val

/-- Runtime state: heap of objects, mutable class method tables, singleton
method tables, direct ancestor lists, and constant alias bindings. -/
structure State where
  heap : ObjId → Option Obj
  methods : ClassId → MethodName → Option Expr
  singletonMethods : ClassId → MethodName → Option Expr
  ancestors : ClassId → List ClassId
  consts : ClassId → Option ClassId

/-- Transitive ancestor linearization: `AncTrans anc k a` holds when `a` is
reachable from `k` through zero or more direct ancestor/mixin edges. A mixin
into `Object`, `Kernel`, or any superclass of `k` therefore changes `k`'s
method lookup. -/
inductive AncTrans (anc : ClassId → List ClassId) : ClassId → ClassId → Prop where
  | refl (k : ClassId) : AncTrans anc k k
  | step {k m a : ClassId} : m ∈ anc k → AncTrans anc m a → AncTrans anc k a

/-- Update one instance variable on one object in the heap. -/
def State.writeIvar (s : State) (oid : ObjId) (x : IvarName) (v : Val) : State :=
  { s with
    heap := fun id =>
      if id = oid then
        match s.heap oid with
        | some o => some { o with ivars := fun y => if y = x then v else o.ivars y }
        | none => none
      else
        s.heap id }

def State.addAncestor (s : State) (host mod : ClassId) : State :=
  { s with ancestors := fun k => if k = host then mod :: s.ancestors k else s.ancestors k }

def State.defineSingleton (s : State) (target : ClassId) (m : MethodName) (body : Expr) : State :=
  { s with
    singletonMethods := fun k n =>
      if k = target ∧ n = m then some body else s.singletonMethods k n }

def State.writeConst (s : State) (name target : ClassId) : State :=
  { s with consts := fun k => if k = name then some target else s.consts k }

def State.copyMethod (s : State) (target : ClassId) (newName oldName : MethodName) : State :=
  { s with
    methods := fun k n =>
      if k = target ∧ n = newName then s.methods target oldName else s.methods k n }

/-- A state's instance method table only holds method bodies belonging to the
named owner class/module in `p.classes`. -/
def State.methodsFrom (p : Program) (s : State) : Prop :=
  ∀ owner m body, s.methods owner m = some body →
    ∃ cls ∈ p.classes, cls.name = owner ∧ ∃ md ∈ cls.methods, md.body = body

/-- Upward closure: every direct ancestor edge out of any class in `reach c`
stays within `reach c`. -/
def State.ancestorsWithin (reach : Reach) (c : ClassId) (s : State) : Prop :=
  ∀ a m, reach c a = true → m ∈ s.ancestors a → reach c m = true

/-- Downward closure: every direct descendant edge into any class in `sub c`
stays within `sub c`. -/
def State.subWithin (sub : Reach) (c : ClassId) (s : State) : Prop :=
  ∀ a m, sub c m = true → m ∈ s.ancestors a → sub c a = true

theorem ancTrans_within {anc : ClassId → List ClassId} {reach : Reach} {c : ClassId}
    (hclosed : ∀ a m, reach c a = true → m ∈ anc a → reach c m = true)
    {k a : ClassId} (ht : AncTrans anc k a) (hk : reach c k = true) :
    reach c a = true := by
  induction ht with
  | refl _ => exact hk
  | step hmem _ ih => exact ih (hclosed _ _ hk hmem)

theorem ancTrans_sub {anc : ClassId → List ClassId} {sub : Reach} {c : ClassId}
    (hdown : ∀ a m, sub c m = true → m ∈ anc a → sub c a = true)
    {k a : ClassId} (ht : AncTrans anc k a) (ha : sub c a = true) :
    sub c k = true := by
  induction ht with
  | refl _ => exact ha
  | step hmem _ ih => exact hdown _ _ (ih ha) hmem

mutual
  /-- Does an expression contain any `havoc`? -/
  def Expr.hasHavoc : Expr → Bool
    | .lit _ => false
    | .ivarRead _ => false
    | .ivarWrite _ rhs => rhs.hasHavoc
    | .seq e1 e2 => e1.hasHavoc || e2.hasHavoc
    | .branch c t e => c.hasHavoc || t.hasHavoc || e.hasHavoc
    | .loop c b => c.hasHavoc || b.hasHavoc
    | .call recv _ args blk =>
        Expr.optHasHavoc recv ||
        Expr.listHasHavoc args ||
        Expr.optHasHavoc blk
    | .mixin _ _ => false
    | .singletonDef _ _ body => body.hasHavoc
    | .singletonCall _ _ args => Expr.listHasHavoc args
    | .constAlias _ _ => false
    | .aliasMethod _ _ _ => false
    | .havoc _ => true

  def Expr.optHasHavoc : Option Expr → Bool
    | some e => e.hasHavoc
    | none => false

  def Expr.listHasHavoc : List Expr → Bool
    | [] => false
    | e :: es => e.hasHavoc || Expr.listHasHavoc es
end

def Program.hasHavoc (p : Program) : Bool :=
  p.classes.any (fun c => c.methods.any (fun m => m.body.hasHavoc)) ||
  p.topLevel.any Expr.hasHavoc

mutual
  /-- Decidable check that every `mixin` and `constAlias` inside `e` respects
  both upward reachability (`reach c`) and downward subclass closure (`sub c`). -/
  def Expr.mixinsClosed (reach sub : Reach) (c : ClassId) : Expr → Bool
    | .lit _ => true
    | .ivarRead _ => true
    | .ivarWrite _ rhs => rhs.mixinsClosed reach sub c
    | .seq e1 e2 => e1.mixinsClosed reach sub c && e2.mixinsClosed reach sub c
    | .branch cond t e =>
        cond.mixinsClosed reach sub c &&
        t.mixinsClosed reach sub c &&
        e.mixinsClosed reach sub c
    | .loop cond b => cond.mixinsClosed reach sub c && b.mixinsClosed reach sub c
    | .call recv _ args blk =>
        Expr.optMixinsClosed reach sub c recv &&
        Expr.listMixinsClosed reach sub c args &&
        Expr.optMixinsClosed reach sub c blk
    | .mixin host mod =>
        (!reach c host || reach c mod) &&
        (!sub c mod || sub c host)
    | .singletonDef _ _ body => body.mixinsClosed reach sub c
    | .singletonCall _ _ args => Expr.listMixinsClosed reach sub c args
    | .constAlias a b => (reach c a == reach c b) && (sub c a == sub c b)
    | .aliasMethod _ _ _ => true
    | .havoc _ => true

  def Expr.optMixinsClosed (reach sub : Reach) (c : ClassId) : Option Expr → Bool
    | some e => e.mixinsClosed reach sub c
    | none => true

  def Expr.listMixinsClosed (reach sub : Reach) (c : ClassId) : List Expr → Bool
    | [] => true
    | e :: es => e.mixinsClosed reach sub c && Expr.listMixinsClosed reach sub c es
end

/-- Decidable check that `(reach c, sub c)` is closed under:
1. Reflexivity (`reach c c`, `sub c c`) and `"Class"` excluded from `sub c`.
2. Implicit ancestors (`Object`, `Kernel`, `BasicObject`) in `reach c`.
3. Every class in `p.classes`:
   - `sub c cls.name → reach c cls.name` (every subclass/includer is in `reach c`),
   - upward superclass closure (`reach c cls.name → reach c sup`),
   - downward superclass closure (`sub c sup → sub c cls.name`),
   - every method body satisfies `mixinsClosed reach sub c`.
4. Every top-level expression satisfies `mixinsClosed reach sub c`.
Checked directly in Lean by `inferIvarType` so `CoreRubyCheck` refuses any plan
that omits a subclass or mixin write. -/
def Program.reachClosed (reach sub : Reach) (c : ClassId) (p : Program) : Bool :=
  reach c c &&
  sub c c &&
  !sub c "Class" &&
  reach c "Object" &&
  reach c "Kernel" &&
  reach c "BasicObject" &&
  p.classes.all (fun cls =>
    (!sub c cls.name || reach c cls.name) &&
    (match cls.superclass with
     | none => true
     | some sup => (!reach c cls.name || reach c sup) && (!sub c sup || sub c cls.name)) &&
    cls.methods.all (fun md => md.body.mixinsClosed reach sub c)) &&
  p.topLevel.all (fun e => e.mixinsClosed reach sub c)

/-- Every singleton method body in `s.singletonMethods` is havoc-free and
respects `mixinsClosed reach sub c`. -/
def State.singletonsClean (reach sub : Reach) (c : ClassId) (s : State) : Prop :=
  ∀ k m body, s.singletonMethods k m = some body →
    body.hasHavoc = false ∧ body.mixinsClosed reach sub c = true

mutual
  /-- Collect all RHS expressions written to `@x` inside an expression. -/
  def Expr.writesTo (x : IvarName) : Expr → List Expr
    | .lit _ => []
    | .ivarRead _ => []
    | .ivarWrite y rhs =>
        let rest := rhs.writesTo x
        if y == x then rhs :: rest else rest
    | .seq e1 e2 => e1.writesTo x ++ e2.writesTo x
    | .branch c t e => c.writesTo x ++ t.writesTo x ++ e.writesTo x
    | .loop c b => c.writesTo x ++ b.writesTo x
    | .call recv _ args blk =>
        Expr.optWritesTo x recv ++
        Expr.listWritesTo x args ++
        Expr.optWritesTo x blk
    | .mixin _ _ => []
    | .singletonDef _ _ _ => []
    | .singletonCall _ _ args => Expr.listWritesTo x args
    | .constAlias _ _ => []
    | .aliasMethod _ _ _ => []
    | .havoc _ => []

  def Expr.optWritesTo (x : IvarName) : Option Expr → List Expr
    | some e => e.writesTo x
    | none => []

  def Expr.listWritesTo (x : IvarName) : List Expr → List Expr
    | [] => []
    | e :: es => e.writesTo x ++ Expr.listWritesTo x es
end

/-- Collect only writes to `@x` whose defining class/module can reach `c`
(or a subclass/includer of `c`) under `reach`, plus top-level writes. -/
def Program.writesReachable (reach : Reach) (c : ClassId) (x : IvarName) (p : Program) : List Expr :=
  (p.classes.filter (fun cls => reach c cls.name)).flatMap
    (fun cls => cls.methods.flatMap (fun m => m.body.writesTo x)) ++
  p.topLevel.flatMap (Expr.writesTo x)

/-- Map a list of expressions through an expression-type hypothesis `exprTy`. -/
def mapOption {α β : Type} (f : α → Option β) : List α → Option (List β)
  | [] => some []
  | a :: as =>
      match f a, mapOption f as with
      | some b, some bs => some (b :: bs)
      | _, _ => none

theorem mapOption_mem {α β : Type} {f : α → Option β} {xs : List α} {ys : List β}
    (h : mapOption f xs = some ys) :
    ∀ x ∈ xs, ∃ y ∈ ys, f x = some y := by
  induction xs generalizing ys with
  | nil => intro x hx; cases hx
  | cons a as ih =>
    simp only [mapOption] at h
    cases hfa : f a with
    | none => simp [hfa] at h
    | some b =>
      cases hmas : mapOption f as with
      | none => simp [hfa, hmas] at h
      | some bs =>
        simp [hfa, hmas] at h
        subst h
        intro x hx
        cases hx with
        | head => exact ⟨b, List.Mem.head _, hfa⟩
        | tail _ hmem =>
          obtain ⟨y, hy, hfy⟩ := ih hmas x hmem
          exact ⟨y, List.Mem.tail _ hy, hfy⟩

/-- The reachability-filtered instance-variable type rule:
Refuses if `p` contains any `havoc`, if `c == "Class"`, or if `(reach, sub)`
fails the decidable `p.reachClosed reach sub c` check (both upward and downward
closure). Otherwise collects only writes to `@x` whose owner satisfies
`reach c owner`, types each RHS via `exprTy`, and includes `Ty.nil`. -/
def inferIvarType (exprTy : Expr → Option Ty) (reach sub : Reach) (p : Program)
    (c : ClassId) (x : IvarName) : Option (List Ty) :=
  if p.hasHavoc || c == "Class" || !p.reachClosed reach sub c then
    none
  else
    match mapOption exprTy (p.writesReachable reach c x) with
    | some ts => some (Ty.nil :: ts)
    | none => none

/-- State invariant covering `c` and all its transitive subclasses/includers:
1. Every object `o` in `s.heap` with `sub c o.klass = true` has `@x` in `ts`.
2. Every method body in `s.methods` comes from its owning class in `p.classes`.
3. Upward closure: `s.ancestorsWithin reach c`.
4. Downward closure: `s.subWithin sub c`.
5. Every singleton method body in `s.singletonMethods` is havoc-free and `mixinsClosed`.
6. Every class in `sub c` is also in `reach c` (needed for any runtime object). -/
def IvarInv (p : Program) (reach sub : Reach) (c : ClassId) (x : IvarName) (ts : List Ty) (s : State) : Prop :=
  (∀ oid o, s.heap oid = some o → sub c o.klass = true → (o.ivars x).inUnion ts) ∧
  s.methodsFrom p ∧
  s.ancestorsWithin reach c ∧
  s.subWithin sub c ∧
  s.singletonsClean reach sub c ∧
  (∀ k, sub c k = true → reach c k = true)

mutual
  /-- Analysis-independent big-step operational semantics of Core Ruby:
  depends only on `p`, never on `reach`, `sub`, or `c`. Normal evaluation
  produces `.val v`; havoc / unmodeled constructs end in uncatchable
  `.exhausted` (P1) without inventing a synthetic Ruby exception. -/
  inductive Eval (p : Program) :
      ObjId → Expr → State → State → Outcome → Prop where
    | lit {self t s v} :
        v.hasTy t →
        Eval p self (.lit t) s s (.val v)
    | ivarRead {self x s o} :
        s.heap self = some o →
        Eval p self (.ivarRead x) s s (.val (o.ivars x))
    | ivarWrite {self x rhs s1 s2 v} :
        Eval p self rhs s1 s2 (.val v) →
        Eval p self (.ivarWrite x rhs) s1 (s2.writeIvar self x v) (.val v)
    | seq {self e1 e2 s1 s2 s3 v1 out} :
        Eval p self e1 s1 s2 (.val v1) →
        Eval p self e2 s2 s3 out →
        Eval p self (.seq e1 e2) s1 s3 out
    | seqExhausted {self e1 e2 s1 s2} :
        Eval p self e1 s1 s2 .exhausted →
        Eval p self (.seq e1 e2) s1 s2 .exhausted
    | branchTrue {self cond t e s1 s2 s3 vc out} :
        Eval p self cond s1 s2 (.val vc) →
        Eval p self t s2 s3 out →
        Eval p self (.branch cond t e) s1 s3 out
    | branchFalse {self cond t e s1 s2 s3 vc out} :
        Eval p self cond s1 s2 (.val vc) →
        Eval p self e s2 s3 out →
        Eval p self (.branch cond t e) s1 s3 out
    | loopDone {self cond b s1 s2 vc} :
        Eval p self cond s1 s2 (.val vc) →
        Eval p self (.loop cond b) s1 s2 (.val .nil)
    | loopStep {self cond b s1 s2 s3 s4 vc vb out} :
        Eval p self cond s1 s2 (.val vc) →
        Eval p self b s2 s3 (.val vb) →
        Eval p self (.loop cond b) s3 s4 out →
        Eval p self (.loop cond b) s1 s4 out
    | callRecv {self recv m args blk s1 s2 s3 s4 s5 rid rklass anc vs vb body out} :
        Eval p self recv s1 s2 (.val (.obj rid rklass)) →
        EvalList p self args s2 s3 vs →
        EvalOpt p self blk s3 s4 vb →
        (s4.heap rid).map Obj.klass = some rklass →
        AncTrans s4.ancestors rklass anc →
        s4.methods anc m = some body →
        Eval p rid body s4 s5 out →
        Eval p self (.call (some recv) m args blk) s1 s5 out
    | callSelf {self m args blk s1 s2 s3 s4 o anc vs vb body out} :
        EvalList p self args s1 s2 vs →
        EvalOpt p self blk s2 s3 vb →
        s3.heap self = some o →
        AncTrans s3.ancestors o.klass anc →
        s3.methods anc m = some body →
        Eval p self body s3 s4 out →
        Eval p self (.call none m args blk) s1 s4 out
    | mixin {self host mod s} :
        Eval p self (.mixin host mod) s (s.addAncestor host mod) (.val .nil)
    | singletonDef {self target m body s} :
        Eval p self (.singletonDef target m body) s (s.defineSingleton target m body) (.val .nil)
    | singletonCall {self target m args s1 s2 s3 vs classOid o body out} :
        EvalList p self args s1 s2 vs →
        s2.heap classOid = some o →
        o.klass = "Class" →
        s2.singletonMethods target m = some body →
        Eval p classOid body s2 s3 out →
        Eval p self (.singletonCall target m args) s1 s3 out
    | constAlias {self name target s} :
        Eval p self (.constAlias name target) s (s.writeConst name target) (.val .nil)
    | aliasMethod {self target newName oldName s} :
        Eval p self (.aliasMethod target newName oldName) s (s.copyMethod target newName oldName) (.val .nil)
    | havoc {self reason s} :
        Eval p self (.havoc reason) s s .exhausted

  inductive EvalList (p : Program) :
      ObjId → List Expr → State → State → List Val → Prop where
    | nil {self s} :
        EvalList p self [] s s []
    | cons {self e es s1 s2 s3 v vs} :
        Eval p self e s1 s2 (.val v) →
        EvalList p self es s2 s3 vs →
        EvalList p self (e :: es) s1 s3 (v :: vs)

  inductive EvalOpt (p : Program) :
      ObjId → Option Expr → State → State → Val → Prop where
    | none {self s} :
        EvalOpt p self none s s .nil
    | some {self e s1 s2 v} :
        Eval p self e s1 s2 (.val v) →
        EvalOpt p self (some e) s1 s2 v
end

/-- Soundness hypothesis on `exprTy` (Steep's Γ): whenever `exprTy e = some t`
and `e` evaluates under `IvarInv` to `.val v`, the resulting value `v` has type `t`. -/
def ExprTySound (p : Program) (reach sub : Reach) (c : ClassId) (exprTy : Expr → Option Ty) : Prop :=
  ∀ x ts self e s1 s2 v t,
    exprTy e = some t →
    IvarInv p reach sub c x ts s1 →
    Eval p self e s1 s2 (.val v) →
    v.hasTy t

/-- Stability of heap object classes across evaluation. -/
def HeapClassStable (s1 s2 : State) : Prop :=
  ∀ oid o, s1.heap oid = some o → ∃ o', s2.heap oid = some o' ∧ o'.klass = o.klass

theorem heapClassStable_refl (s : State) : HeapClassStable s s :=
  fun _ o h => ⟨o, h, rfl⟩

theorem heapClassStable_trans {s1 s2 s3 : State}
    (h12 : HeapClassStable s1 s2) (h23 : HeapClassStable s2 s3) :
    HeapClassStable s1 s3 := by
  intro oid o h1
  obtain ⟨o2, h2, hk2⟩ := h12 oid o h1
  obtain ⟨o3, h3, hk3⟩ := h23 oid o2 h2
  exact ⟨o3, h3, hk3.trans hk2⟩

theorem heapClassStable_writeIvar (s : State) (oid : ObjId) (x : IvarName) (v : Val) :
    HeapClassStable s (s.writeIvar oid x v) := by
  intro id o h
  simp only [State.writeIvar]
  by_cases hid : id = oid
  · subst hid
    simp only [if_true, h]
    exact ⟨_, rfl, rfl⟩
  · simp only [if_neg hid]
    exact ⟨o, h, rfl⟩

/-- Every write to `@x` inside `e` is typed in `ts` when `self` has a class in `sub c`. -/
def WritesSafe (sub : Reach) (c : ClassId) (x : IvarName) (ts : List Ty) (exprTy : Expr → Option Ty)
    (self : ObjId) (e : Expr) (s : State) : Prop :=
  (∀ o, s.heap self = some o → sub c o.klass = true → ∀ rhs ∈ e.writesTo x, ∃ t ∈ ts, exprTy rhs = some t)

def ListWritesSafe (sub : Reach) (c : ClassId) (x : IvarName) (ts : List Ty) (exprTy : Expr → Option Ty)
    (self : ObjId) (es : List Expr) (s : State) : Prop :=
  (∀ o, s.heap self = some o → sub c o.klass = true → ∀ rhs ∈ Expr.listWritesTo x es, ∃ t ∈ ts, exprTy rhs = some t)

def OptWritesSafe (sub : Reach) (c : ClassId) (x : IvarName) (ts : List Ty) (exprTy : Expr → Option Ty)
    (self : ObjId) (oe : Option Expr) (s : State) : Prop :=
  (∀ o, s.heap self = some o → sub c o.klass = true → ∀ rhs ∈ Expr.optWritesTo x oe, ∃ t ∈ ts, exprTy rhs = some t)

/-- Program-level well-formedness derived from `inferIvarType ... = some ts`. -/
def ProgGood (p : Program) (reach sub : Reach) (exprTy : Expr → Option Ty)
    (c : ClassId) (x : IvarName) (ts : List Ty) : Prop :=
  sub c "Class" = false ∧
  sub c c = true ∧
  (∀ cls ∈ p.classes, ∀ md ∈ cls.methods,
    md.body.hasHavoc = false ∧ md.body.mixinsClosed reach sub c = true) ∧
  (∀ cls ∈ p.classes, reach c cls.name = true → ∀ md ∈ cls.methods,
    ∀ rhs ∈ md.body.writesTo x, ∃ t ∈ ts, exprTy rhs = some t)

/-- Helper: `writeIvar` preserves `IvarInv` when either `self`'s class is not in
`sub c`, or the written value `v` is in `ts`. -/
theorem writeIvar_preserves_inv {p reach sub c x ts s self y v}
    (hinv : IvarInv p reach sub c x ts s)
    (hv : (∀ o, s.heap self = some o → sub c o.klass = true → y = x → v.inUnion ts)) :
    IvarInv p reach sub c x ts (s.writeIvar self y v) := by
  refine ⟨?_, hinv.2.1, hinv.2.2.1, hinv.2.2.2.1, hinv.2.2.2.2.1, hinv.2.2.2.2.2⟩
  intro oid o hheap hk
  simp only [State.writeIvar] at hheap
  by_cases hid : oid = self
  · subst hid
    simp only [if_true] at hheap
    cases hs : s.heap oid with
    | none => simp [hs] at hheap
    | some o0 =>
      simp only [hs, Option.some.injEq] at hheap
      subst hheap
      by_cases hyx : x = y
      · subst hyx
        simp only [if_true]
        exact hv o0 hs hk rfl
      · simp only [if_neg hyx]
        exact hinv.1 oid o0 hs hk
  · simp only [if_neg hid] at hheap
    exact hinv.1 oid o hheap hk

theorem self_class_unchanged {s1 s2 : State} {self : ObjId}
    (hstab : HeapClassStable s1 s2)
    (hdom : ∀ oid, s2.heap oid = none ↔ s1.heap oid = none) :
    ∀ o2, s2.heap self = some o2 → ∃ o1, s1.heap self = some o1 ∧ o1.klass = o2.klass := by
  intro o2 h2
  cases h1 : s1.heap self with
  | none =>
    have := (hdom self).mpr h1
    rw [this] at h2
    cases h2
  | some o1 =>
    obtain ⟨o2', h2', hk⟩ := hstab self o1 h1
    rw [h2] at h2'
    cases h2'
    exact ⟨o1, rfl, hk.symm⟩

mutual
  private theorem go_eval {p reach sub exprTy c x ts}
      (hGamma : ExprTySound p reach sub c exprTy)
      (hprog : ProgGood p reach sub exprTy c x ts)
      {self e s1 s2 out} (heval : Eval p self e s1 s2 out)
      (hinv : IvarInv p reach sub c x ts s1)
      (hnoHavoc : e.hasHavoc = false)
      (hmc : e.mixinsClosed reach sub c = true)
      (hsafe : WritesSafe sub c x ts exprTy self e s1) :
      IvarInv p reach sub c x ts s2 ∧ HeapClassStable s1 s2 ∧ (∀ oid, s2.heap oid = none ↔ s1.heap oid = none) ∧ out ≠ .exhausted := by
      match heval with
      | .lit _ =>
        exact ⟨hinv, heapClassStable_refl s1, fun _ => Iff.rfl, by simp⟩
      | .ivarRead _ =>
        exact ⟨hinv, heapClassStable_refl s1, fun _ => Iff.rfl, by simp⟩
      | .ivarWrite (x := y) (rhs := rhs) (s2 := s2') (v := v) hrhs =>
        simp only [Expr.hasHavoc] at hnoHavoc
        simp only [Expr.mixinsClosed] at hmc
        have hsafe_rhs : WritesSafe sub c x ts exprTy self rhs s1 := by
          intro o ho hk r hr
          apply hsafe o ho hk r
          simp only [Expr.writesTo]
          split
          · exact List.Mem.tail _ hr
          · exact hr
        obtain ⟨hinv2, hstab, hdom, _⟩ := go_eval hGamma hprog hrhs hinv hnoHavoc hmc hsafe_rhs
        refine ⟨writeIvar_preserves_inv hinv2 ?_, heapClassStable_trans hstab (heapClassStable_writeIvar _ _ _ _), ?_, by simp⟩
        · intro o2 h2 hk2 hyx
          subst hyx
          obtain ⟨o1, h1, hk1⟩ := self_class_unchanged hstab hdom o2 h2
          rw [← hk1] at hk2
          have hmem : rhs ∈ (Expr.ivarWrite y rhs).writesTo y := by
            simp only [Expr.writesTo, beq_self_eq_true, if_true]
            exact List.Mem.head _
          obtain ⟨t, ht, hety⟩ := hsafe o1 h1 hk2 rhs hmem
          exact ⟨t, ht, hGamma y ts self rhs s1 _ v t hety hinv hrhs⟩
        · intro oid
          simp only [State.writeIvar]
          by_cases hid : oid = self
          · subst hid
            simp only [if_true]
            cases hs2 : s2'.heap oid with
            | none => simp [hdom oid |>.mp hs2]
            | some o2 =>
              simp only [reduceCtorEq, false_iff]
              intro h1
              have := (hdom oid).mpr h1
              rw [this] at hs2
              cases hs2
          · simp only [if_neg hid]
            exact hdom oid
      | .seq (e1 := e1) (e2 := e2) (s2 := s2') he1 he2 =>
        simp only [Expr.hasHavoc, Bool.or_eq_false_iff] at hnoHavoc
        simp only [Expr.mixinsClosed, Bool.and_eq_true] at hmc
        have hsafe1 : WritesSafe sub c x ts exprTy self e1 s1 := by
          intro o ho hk r hr
          exact hsafe o ho hk r (List.mem_append_left _ hr)
        obtain ⟨hinv2, hstab1, hdom1, _⟩ := go_eval hGamma hprog he1 hinv hnoHavoc.1 hmc.1 hsafe1
        have hsafe2 : WritesSafe sub c x ts exprTy self e2 s2' := by
          intro o2 h2 hk2 r hr
          obtain ⟨o1, h1, hk1⟩ := self_class_unchanged hstab1 hdom1 o2 h2
          rw [← hk1] at hk2
          exact hsafe o1 h1 hk2 r (List.mem_append_right _ hr)
        obtain ⟨hinv3, hstab2, hdom2, hne⟩ := go_eval hGamma hprog he2 hinv2 hnoHavoc.2 hmc.2 hsafe2
        exact ⟨hinv3, heapClassStable_trans hstab1 hstab2, fun oid => (hdom2 oid).trans (hdom1 oid), hne⟩
      | .seqExhausted (e1 := e1) (e2 := e2) he1 =>
        simp only [Expr.hasHavoc, Bool.or_eq_false_iff] at hnoHavoc
        simp only [Expr.mixinsClosed, Bool.and_eq_true] at hmc
        have hsafe1 : WritesSafe sub c x ts exprTy self e1 s1 := by
          intro o ho hk r hr
          exact hsafe o ho hk r (List.mem_append_left _ hr)
        obtain ⟨_, _, _, hne⟩ := go_eval hGamma hprog he1 hinv hnoHavoc.1 hmc.1 hsafe1
        exact absurd rfl hne
      | .branchTrue (cond := cond) (t := t) (e := e) (s2 := s2') hcond ht =>
        simp only [Expr.hasHavoc, Bool.or_eq_false_iff] at hnoHavoc
        simp only [Expr.mixinsClosed, Bool.and_eq_true] at hmc
        have hsafe1 : WritesSafe sub c x ts exprTy self cond s1 := by
          intro o ho hk r hr
          exact hsafe o ho hk r (List.mem_append_left _ (List.mem_append_left _ hr))
        obtain ⟨hinv2, hstab1, hdom1, _⟩ := go_eval hGamma hprog hcond hinv hnoHavoc.1.1 hmc.1.1 hsafe1
        have hsafe2 : WritesSafe sub c x ts exprTy self t s2' := by
          intro o2 h2 hk2 r hr
          obtain ⟨o1, h1, hk1⟩ := self_class_unchanged hstab1 hdom1 o2 h2
          rw [← hk1] at hk2
          exact hsafe o1 h1 hk2 r (List.mem_append_left _ (List.mem_append_right _ hr))
        obtain ⟨hinv3, hstab2, hdom2, hne⟩ := go_eval hGamma hprog ht hinv2 hnoHavoc.1.2 hmc.1.2 hsafe2
        exact ⟨hinv3, heapClassStable_trans hstab1 hstab2, fun oid => (hdom2 oid).trans (hdom1 oid), hne⟩
      | .branchFalse (cond := cond) (t := t) (e := e) (s2 := s2') hcond he =>
        simp only [Expr.hasHavoc, Bool.or_eq_false_iff] at hnoHavoc
        simp only [Expr.mixinsClosed, Bool.and_eq_true] at hmc
        have hsafe1 : WritesSafe sub c x ts exprTy self cond s1 := by
          intro o ho hk r hr
          exact hsafe o ho hk r (List.mem_append_left _ (List.mem_append_left _ hr))
        obtain ⟨hinv2, hstab1, hdom1, _⟩ := go_eval hGamma hprog hcond hinv hnoHavoc.1.1 hmc.1.1 hsafe1
        have hsafe2 : WritesSafe sub c x ts exprTy self e s2' := by
          intro o2 h2 hk2 r hr
          obtain ⟨o1, h1, hk1⟩ := self_class_unchanged hstab1 hdom1 o2 h2
          rw [← hk1] at hk2
          exact hsafe o1 h1 hk2 r (List.mem_append_right _ hr)
        obtain ⟨hinv3, hstab2, hdom2, hne⟩ := go_eval hGamma hprog he hinv2 hnoHavoc.2 hmc.2 hsafe2
        exact ⟨hinv3, heapClassStable_trans hstab1 hstab2, fun oid => (hdom2 oid).trans (hdom1 oid), hne⟩
      | .loopDone (cond := cond) (b := b) hcond =>
        simp only [Expr.hasHavoc, Bool.or_eq_false_iff] at hnoHavoc
        simp only [Expr.mixinsClosed, Bool.and_eq_true] at hmc
        have hsafe1 : WritesSafe sub c x ts exprTy self cond s1 := by
          intro o ho hk r hr
          exact hsafe o ho hk r (List.mem_append_left _ hr)
        obtain ⟨hinv2, hstab, hdom, _⟩ := go_eval hGamma hprog hcond hinv hnoHavoc.1 hmc.1 hsafe1
        exact ⟨hinv2, hstab, hdom, by simp⟩
      | .loopStep (cond := cond) (b := b) (s2 := s2') (s3 := s3') hcond hb hrest =>
        have hnoHavoc_loop := hnoHavoc
        have hmc_loop := hmc
        simp only [Expr.hasHavoc, Bool.or_eq_false_iff] at hnoHavoc
        simp only [Expr.mixinsClosed, Bool.and_eq_true] at hmc
        have hsafe1 : WritesSafe sub c x ts exprTy self cond s1 := by
          intro o ho hk r hr
          exact hsafe o ho hk r (List.mem_append_left _ hr)
        obtain ⟨hinv2, hstab1, hdom1, _⟩ := go_eval hGamma hprog hcond hinv hnoHavoc.1 hmc.1 hsafe1
        have hsafe2 : WritesSafe sub c x ts exprTy self b s2' := by
          intro o2 h2 hk2 r hr
          obtain ⟨o1, h1, hk1⟩ := self_class_unchanged hstab1 hdom1 o2 h2
          rw [← hk1] at hk2
          exact hsafe o1 h1 hk2 r (List.mem_append_right _ hr)
        obtain ⟨hinv3, hstab2, hdom2, _⟩ := go_eval hGamma hprog hb hinv2 hnoHavoc.2 hmc.2 hsafe2
        have hstab12 := heapClassStable_trans hstab1 hstab2
        have hdom12 : ∀ oid, s3'.heap oid = none ↔ s1.heap oid = none := fun oid => (hdom2 oid).trans (hdom1 oid)
        have hsafe3 : WritesSafe sub c x ts exprTy self (.loop cond b) s3' := by
          intro o3 h3 hk3 r hr
          obtain ⟨o1, h1, hk1⟩ := self_class_unchanged hstab12 hdom12 o3 h3
          rw [← hk1] at hk3
          exact hsafe o1 h1 hk3 r hr
        obtain ⟨hinv4, hstab3, hdom3, hne⟩ := go_eval hGamma hprog hrest hinv3 hnoHavoc_loop hmc_loop hsafe3
        exact ⟨hinv4, heapClassStable_trans hstab12 hstab3, fun oid => (hdom3 oid).trans (hdom12 oid), hne⟩
      | .callRecv (recv := recv) (args := args) (blk := blk) (s2 := s2') (s3 := s3') (s4 := s4) (rid := rid) (rklass := rklass) (body := body) hrecv hargs hblk hrid hanc hmeth hbody =>
        simp only [Expr.hasHavoc, Bool.or_eq_false_iff] at hnoHavoc
        simp only [Expr.mixinsClosed, Bool.and_eq_true] at hmc
        have hsaferecv : WritesSafe sub c x ts exprTy self recv s1 := by
          intro o ho hk r hr
          exact hsafe o ho hk r (List.mem_append_left _ (List.mem_append_left _ hr))
        obtain ⟨hinv2, hstab1, hdom1, _⟩ := go_eval hGamma hprog hrecv hinv hnoHavoc.1.1 hmc.1.1 hsaferecv
        have hsafeargs : ListWritesSafe sub c x ts exprTy self args s2' := by
          intro o2 h2 hk2 r hr
          obtain ⟨o1, h1, hk1⟩ := self_class_unchanged hstab1 hdom1 o2 h2
          rw [← hk1] at hk2
          exact hsafe o1 h1 hk2 r (List.mem_append_left _ (List.mem_append_right _ hr))
        obtain ⟨hinv3, hstab2, hdom2⟩ := go_list hGamma hprog hargs hinv2 hnoHavoc.1.2 hmc.1.2 hsafeargs
        have hstab12 := heapClassStable_trans hstab1 hstab2
        have hdom12 : ∀ oid, s3'.heap oid = none ↔ s1.heap oid = none := fun oid => (hdom2 oid).trans (hdom1 oid)
        have hsafeblk : OptWritesSafe sub c x ts exprTy self blk s3' := by
          intro o3 h3 hk3 r hr
          obtain ⟨o1, h1, hk1⟩ := self_class_unchanged hstab12 hdom12 o3 h3
          rw [← hk1] at hk3
          exact hsafe o1 h1 hk3 r (List.mem_append_right _ hr)
        obtain ⟨hinv4, hstab3, hdom3⟩ := go_opt hGamma hprog hblk hinv3 hnoHavoc.2 hmc.2 hsafeblk
        have hstab123 := heapClassStable_trans hstab12 hstab3
        have hdom123 : ∀ oid, s4.heap oid = none ↔ s1.heap oid = none := fun oid => (hdom3 oid).trans (hdom12 oid)
        obtain ⟨cls, hcls, hclsName, md, hmd, hmdBody⟩ := hinv4.2.1 _ _ _ hmeth
        have ⟨hbodyNoHavoc, hbodyMC⟩ := hprog.2.2.1 cls hcls md hmd
        rw [hmdBody] at hbodyNoHavoc hbodyMC
        have hsafebody : WritesSafe sub c x ts exprTy rid body s4 := by
          intro o4 h4 hk4 r hr
          rw [h4] at hrid
          simp only [Option.map_some, Option.some.injEq] at hrid
          have hsub_rk : sub c rklass = true := hrid ▸ hk4
          have hreach_rk : reach c rklass = true := hinv4.2.2.2.2.2 rklass hsub_rk
          have hreach : reach c cls.name = true := by
            rw [hclsName]
            exact ancTrans_within hinv4.2.2.1 hanc hreach_rk
          rw [← hmdBody] at hr
          exact hprog.2.2.2 cls hcls hreach md hmd r hr
        obtain ⟨hinv5, hstab4, hdom4, hne⟩ := go_eval hGamma hprog hbody hinv4 hbodyNoHavoc hbodyMC hsafebody
        exact ⟨hinv5, heapClassStable_trans hstab123 hstab4, fun oid => (hdom4 oid).trans (hdom123 oid), hne⟩
      | .callSelf (args := args) (blk := blk) (s2 := s2') (s3 := s3) (o := o) (body := body) hargs hblk hself hanc hmeth hbody =>
        simp only [Expr.hasHavoc, Bool.or_eq_false_iff] at hnoHavoc
        simp only [Expr.mixinsClosed, Bool.and_eq_true] at hmc
        have hsafeargs : ListWritesSafe sub c x ts exprTy self args s1 := by
          intro o1 h1 hk1 r hr
          exact hsafe o1 h1 hk1 r (List.mem_append_left _ (List.mem_append_right _ hr))
        obtain ⟨hinv2, hstab1, hdom1⟩ := go_list hGamma hprog hargs hinv hnoHavoc.1.2 hmc.1.2 hsafeargs
        have hsafeblk : OptWritesSafe sub c x ts exprTy self blk s2' := by
          intro o2 h2 hk2 r hr
          obtain ⟨o1, h1, hk1⟩ := self_class_unchanged hstab1 hdom1 o2 h2
          rw [← hk1] at hk2
          exact hsafe o1 h1 hk2 r (List.mem_append_right _ hr)
        obtain ⟨hinv3, hstab2, hdom2⟩ := go_opt hGamma hprog hblk hinv2 hnoHavoc.2 hmc.2 hsafeblk
        have hstab12 := heapClassStable_trans hstab1 hstab2
        have hdom12 : ∀ oid, s3.heap oid = none ↔ s1.heap oid = none := fun oid => (hdom2 oid).trans (hdom1 oid)
        obtain ⟨cls, hcls, hclsName, md, hmd, hmdBody⟩ := hinv3.2.1 _ _ _ hmeth
        have ⟨hbodyNoHavoc, hbodyMC⟩ := hprog.2.2.1 cls hcls md hmd
        rw [hmdBody] at hbodyNoHavoc hbodyMC
        have hsafebody : WritesSafe sub c x ts exprTy self body s3 := by
          intro o3 h3 hk3 r hr
          rw [hself] at h3
          cases h3
          have hreach_ok : reach c o.klass = true := hinv3.2.2.2.2.2 o.klass hk3
          have hreach : reach c cls.name = true := by
            rw [hclsName]
            exact ancTrans_within hinv3.2.2.1 hanc hreach_ok
          rw [← hmdBody] at hr
          exact hprog.2.2.2 cls hcls hreach md hmd r hr
        obtain ⟨hinv4, hstab3, hdom3, hne⟩ := go_eval hGamma hprog hbody hinv3 hbodyNoHavoc hbodyMC hsafebody
        exact ⟨hinv4, heapClassStable_trans hstab12 hstab3, fun oid => (hdom3 oid).trans (hdom12 oid), hne⟩
      | .mixin (host := host) (mod := mod) =>
        simp only [Expr.mixinsClosed, Bool.and_eq_true, Bool.or_eq_true, Bool.not_eq_true'] at hmc
        refine ⟨⟨hinv.1, hinv.2.1, ?_, ?_, hinv.2.2.2.2.1, hinv.2.2.2.2.2⟩, heapClassStable_refl s1, fun _ => Iff.rfl, by simp⟩
        · intro a m ha hm
          simp only [State.addAncestor] at hm
          by_cases hha : a = host
          · subst hha
            simp only [if_true] at hm
            cases hm with
            | head =>
              cases hmc.1 with
              | inl hfalse => rw [ha] at hfalse; cases hfalse
              | inr hmod => exact hmod
            | tail _ htail => exact hinv.2.2.1 _ m ha htail
          · simp only [if_neg hha] at hm
            exact hinv.2.2.1 a m ha hm
        · intro a m hm hmem
          simp only [State.addAncestor] at hmem
          by_cases hha : a = host
          · subst hha
            simp only [if_true] at hmem
            cases hmem with
            | head =>
              cases hmc.2 with
              | inl hfalse => rw [hm] at hfalse; cases hfalse
              | inr hhost => exact hhost
            | tail _ htail => exact hinv.2.2.2.1 _ m hm htail
          · simp only [if_neg hha] at hmem
            exact hinv.2.2.2.1 a m hm hmem
      | .singletonDef (target := target) (m := m) (body := body) =>
        simp only [Expr.hasHavoc] at hnoHavoc
        simp only [Expr.mixinsClosed] at hmc
        refine ⟨⟨hinv.1, hinv.2.1, hinv.2.2.1, hinv.2.2.2.1, ?_, hinv.2.2.2.2.2⟩, heapClassStable_refl s1, fun _ => Iff.rfl, by simp⟩
        intro k n b hsm
        simp only [State.defineSingleton] at hsm
        by_cases hkn : k = target ∧ n = m
        · simp only [if_pos hkn, Option.some.injEq] at hsm
          subst hsm
          exact ⟨hnoHavoc, hmc⟩
        · simp only [if_neg hkn] at hsm
          exact hinv.2.2.2.2.1 k n b hsm
      | .singletonCall (args := args) (s2 := s2') (classOid := classOid) (o := o) (body := body) hargs hco hclass hsm hbody =>
        simp only [Expr.hasHavoc] at hnoHavoc
        simp only [Expr.mixinsClosed] at hmc
        have hsafeargs : ListWritesSafe sub c x ts exprTy self args s1 := by
          intro o1 h1 hk1 r hr
          exact hsafe o1 h1 hk1 r hr
        obtain ⟨hinv2, hstab1, hdom1⟩ := go_list hGamma hprog hargs hinv hnoHavoc hmc hsafeargs
        have ⟨hbodyNoHavoc, hbodyMC⟩ := hinv2.2.2.2.2.1 _ _ _ hsm
        have hsafebody : WritesSafe sub c x ts exprTy classOid body s2' := by
          intro o2 h2 hk2
          rw [hco] at h2
          cases h2
          rw [hclass] at hk2
          rw [hprog.1] at hk2
          cases hk2
        obtain ⟨hinv3, hstab2, hdom2, hne⟩ := go_eval hGamma hprog hbody hinv2 hbodyNoHavoc hbodyMC hsafebody
        exact ⟨hinv3, heapClassStable_trans hstab1 hstab2, fun oid => (hdom2 oid).trans (hdom1 oid), hne⟩
      | .constAlias =>
        exact ⟨hinv, heapClassStable_refl s1, fun _ => Iff.rfl, by simp⟩
      | .aliasMethod (target := target) (newName := newName) (oldName := oldName) =>
        refine ⟨⟨hinv.1, ?_, hinv.2.2.1, hinv.2.2.2.1, hinv.2.2.2.2.1, hinv.2.2.2.2.2⟩, heapClassStable_refl s1, fun _ => Iff.rfl, by simp⟩
        intro owner m body hmeth
        simp only [State.copyMethod] at hmeth
        by_cases htm : owner = target ∧ m = newName
        · simp only [if_pos htm] at hmeth
          obtain ⟨rfl, rfl⟩ := htm
          exact hinv.2.1 owner oldName body hmeth
        · simp only [if_neg htm] at hmeth
          exact hinv.2.1 owner m body hmeth
      | .havoc =>
        simp [Expr.hasHavoc] at hnoHavoc

  private theorem go_list {p reach sub exprTy c x ts}
      (hGamma : ExprTySound p reach sub c exprTy)
      (hprog : ProgGood p reach sub exprTy c x ts)
      {self es s1 s2 vs} (heval : EvalList p self es s1 s2 vs)
      (hinv : IvarInv p reach sub c x ts s1)
      (hnoHavoc : Expr.listHasHavoc es = false)
      (hmc : Expr.listMixinsClosed reach sub c es = true)
      (hsafe : ListWritesSafe sub c x ts exprTy self es s1) :
      IvarInv p reach sub c x ts s2 ∧ HeapClassStable s1 s2 ∧ (∀ oid, s2.heap oid = none ↔ s1.heap oid = none) := by
      match heval with
      | .nil =>
        exact ⟨hinv, heapClassStable_refl s1, fun _ => Iff.rfl⟩
      | .cons (e := e) (es := es') (s2 := s2') he hes =>
        simp only [Expr.listHasHavoc, Bool.or_eq_false_iff] at hnoHavoc
        simp only [Expr.listMixinsClosed, Bool.and_eq_true] at hmc
        have hsafe1 : WritesSafe sub c x ts exprTy self e s1 := by
          intro o ho hk r hr
          exact hsafe o ho hk r (List.mem_append_left _ hr)
        obtain ⟨hinv2, hstab1, hdom1, _⟩ := go_eval hGamma hprog he hinv hnoHavoc.1 hmc.1 hsafe1
        have hsafe2 : ListWritesSafe sub c x ts exprTy self es' s2' := by
          intro o2 h2 hk2 r hr
          obtain ⟨o1, h1, hk1⟩ := self_class_unchanged hstab1 hdom1 o2 h2
          rw [← hk1] at hk2
          exact hsafe o1 h1 hk2 r (List.mem_append_right _ hr)
        obtain ⟨hinv3, hstab2, hdom2⟩ := go_list hGamma hprog hes hinv2 hnoHavoc.2 hmc.2 hsafe2
        exact ⟨hinv3, heapClassStable_trans hstab1 hstab2, fun oid => (hdom2 oid).trans (hdom1 oid)⟩

  private theorem go_opt {p reach sub exprTy c x ts}
      (hGamma : ExprTySound p reach sub c exprTy)
      (hprog : ProgGood p reach sub exprTy c x ts)
      {self oe s1 s2 v} (heval : EvalOpt p self oe s1 s2 v)
      (hinv : IvarInv p reach sub c x ts s1)
      (hnoHavoc : Expr.optHasHavoc oe = false)
      (hmc : Expr.optMixinsClosed reach sub c oe = true)
      (hsafe : OptWritesSafe sub c x ts exprTy self oe s1) :
      IvarInv p reach sub c x ts s2 ∧ HeapClassStable s1 s2 ∧ (∀ oid, s2.heap oid = none ↔ s1.heap oid = none) := by
      match heval with
      | .none =>
        exact ⟨hinv, heapClassStable_refl s1, fun _ => Iff.rfl⟩
      | .some he =>
        obtain ⟨hinv2, hstab, hdom, _⟩ := go_eval hGamma hprog he hinv hnoHavoc hmc hsafe
        exact ⟨hinv2, hstab, hdom⟩
end

/-- Soundness of `inferIvarType` over `c` and all its transitive subclasses/includers:
If `inferIvarType exprTy reach sub p c x = some ts` (which checks havoc-freedom
and both upward and downward closure via `p.reachClosed reach sub c`), `exprTy`
is sound, and `e ∈ p.topLevel` evaluates under analysis-independent `Eval` from
a state satisfying `IvarInv`, then `IvarInv` holds in `s2` AND every object `o`
in `s2.heap` whose class has `c` as a transitive ancestor (`AncTrans s2.ancestors o.klass c`)
has `@x` in `ts`. -/
theorem inferIvarType_sound {exprTy reach sub p c x ts}
    (hinfer : inferIvarType exprTy reach sub p c x = some ts)
    (hGamma : ExprTySound p reach sub c exprTy)
    {self e s1 s2 out}
    (he : e ∈ p.topLevel)
    (hinv : IvarInv p reach sub c x ts s1)
    (heval : Eval p self e s1 s2 out) :
    IvarInv p reach sub c x ts s2 ∧
    out ≠ .exhausted ∧
    (∀ oid o, s2.heap oid = some o → AncTrans s2.ancestors o.klass c → (o.ivars x).inUnion ts) := by
  simp only [inferIvarType] at hinfer
  by_cases hbad : (p.hasHavoc || c == "Class" || !p.reachClosed reach sub c) = true
  · simp [hbad] at hinfer
  · simp only [Bool.not_eq_true] at hbad
    simp only [hbad, Bool.false_eq_true, ↓reduceIte] at hinfer
    simp only [Bool.or_eq_false_iff, Bool.not_eq_false', beq_eq_false_iff_ne] at hbad
    obtain ⟨⟨hnoHavoc, _⟩, hrc⟩ := hbad
    cases hmap : mapOption exprTy (p.writesReachable reach c x) with
    | none => simp [hmap] at hinfer
    | some ws =>
      simp only [hmap, Option.some.injEq] at hinfer
      subst hinfer
      simp only [Program.hasHavoc, Bool.or_eq_false_iff, List.any_eq_false, Bool.not_eq_true] at hnoHavoc
      simp only [Program.reachClosed, Bool.and_eq_true, Bool.not_eq_true', List.all_eq_true] at hrc
      obtain ⟨⟨⟨⟨⟨⟨⟨_, hsubSelf⟩, hsubNotClass⟩, _⟩, _⟩, _⟩, hrcClasses⟩, hrcTop⟩ := hrc
      have hprog : ProgGood p reach sub exprTy c x (Ty.nil :: ws) := by
        refine ⟨hsubNotClass, hsubSelf, ?_, ?_⟩
        · intro cls hcls md hmd
          have h1 := hnoHavoc.1 cls hcls
          have h2 := (hrcClasses cls hcls).2 md hmd
          exact ⟨h1 md hmd, h2⟩
        · intro cls hcls hreach md hmd rhs hrhs
          have hmem : rhs ∈ p.writesReachable reach c x := by
            simp only [Program.writesReachable, List.mem_append, List.mem_flatMap, List.mem_filter]
            left
            exact ⟨cls, ⟨hcls, hreach⟩, md, hmd, hrhs⟩
          obtain ⟨t, ht, hft⟩ := mapOption_mem hmap rhs hmem
          exact ⟨t, List.Mem.tail _ ht, hft⟩
      have heNoHavoc : e.hasHavoc = false := hnoHavoc.2 e he
      have heMC : e.mixinsClosed reach sub c = true := hrcTop e he
      have hsafe : WritesSafe sub c x (Ty.nil :: ws) exprTy self e s1 := by
        intro _ _ _ rhs hrhs
        have hmem : rhs ∈ p.writesReachable reach c x := by
          simp only [Program.writesReachable, List.mem_append, List.mem_flatMap]
          right
          exact ⟨e, he, hrhs⟩
        obtain ⟨t, ht, hft⟩ := mapOption_mem hmap rhs hmem
        exact ⟨t, List.Mem.tail _ ht, hft⟩
      obtain ⟨hinv2, _, _, hne⟩ := go_eval hGamma hprog heval hinv heNoHavoc heMC hsafe
      refine ⟨hinv2, hne, ?_⟩
      intro oid o ho hanc
      have hsub : sub c o.klass = true := ancTrans_sub hinv2.2.2.2.1 hanc hsubSelf
      exact hinv2.1 oid o ho hsub

/-- Soundness of the havoc boundary: if `p` contains any `havoc`,
`inferIvarType` refuses to assign a non-untyped type. -/
theorem havoc_refuses {exprTy reach sub p c x}
    (hh : p.hasHavoc = true) :
    inferIvarType exprTy reach sub p c x = none := by
  simp [inferIvarType, hh]

/-- Uncatchable `exhausted` (P1): any `havoc` expression ends in `.exhausted`
without inventing a synthetic Ruby exception. -/
theorem havoc_yields_exhausted (p : Program) (self : ObjId) (reason : String) (s : State) :
    Eval p self (.havoc reason) s s .exhausted :=
  Eval.havoc

/-! ## Method Return Type Rule (`inferResultType`) -/

/-- All method definitions named `m` across classes/modules in `p` that satisfy
`reach c cls.name`. -/
def Program.reachableDefs (reach : Reach) (c : ClassId) (m : MethodName) (p : Program) :
    List (ClassId × Expr) :=
  (p.classes.filter (fun cls => reach c cls.name)).flatMap fun cls =>
    (cls.methods.filter (fun md => md.name == m)).map fun md => (cls.name, md.body)

/-- Decidable check that `m` has a unique definition in `reach c`, owned by `c`
itself (no subclass override, no mixin method of the same name, no reopened
duplicate `def`). -/
def Program.uniqueMethodBody (reach : Reach) (c : ClassId) (m : MethodName) (p : Program) :
    Option Expr :=
  match p.reachableDefs reach c m with
  | [(owner, body)] => if owner == c then some body else none
  | _ => none

/-- A state's method table is exact for `p` when every entry `s.methods owner m = some body`
corresponds to a `MethodDef` with name `m` and body `body` in `p.classes` for `owner`. -/
def State.methodsExact (p : Program) (s : State) : Prop :=
  ∀ owner m body, s.methods owner m = some body →
    ∃ cls ∈ p.classes, cls.name = owner ∧ ∃ md ∈ cls.methods, md.name = m ∧ md.body = body

theorem uniqueMethodBody_spec {reach : Reach} {c : ClassId} {m : MethodName}
    {p : Program} {body : Expr}
    (hu : p.uniqueMethodBody reach c m = some body)
    {owner : ClassId} {body' : Expr}
    (hreach : reach c owner = true)
    (hcls : ∃ cls ∈ p.classes, cls.name = owner ∧ ∃ md ∈ cls.methods, md.name = m ∧ md.body = body') :
    owner = c ∧ body' = body := by
  simp only [Program.uniqueMethodBody] at hu
  cases hdefs : p.reachableDefs reach c m with
  | nil => simp [hdefs] at hu
  | cons pair rest =>
    cases rest with
    | cons _ _ => simp [hdefs] at hu
    | nil =>
      obtain ⟨ow, bd⟩ := pair
      simp only [hdefs] at hu
      split at hu
      · rename_i heq
        simp only [Option.some.injEq] at hu
        subst hu
        have how : ow = c := beq_iff_eq.mp heq
        subst how
        obtain ⟨cls, hclsMem, hclsName, md, hmdMem, hmdName, hmdBody⟩ := hcls
        have hmem : (owner, body') ∈ p.reachableDefs reach ow m := by
          simp only [Program.reachableDefs, List.mem_flatMap, List.mem_filter, List.mem_map]
          refine ⟨cls, ⟨hclsMem, hclsName.symm ▸ hreach⟩, md, ⟨hmdMem, beq_iff_eq.mpr hmdName⟩, ?_⟩
          exact Prod.ext hclsName hmdBody
        rw [hdefs] at hmem
        simp only [List.mem_singleton, Prod.mk.injEq] at hmem
        exact hmem
      · simp at hu

mutual
  /-- Decidable check that an expression contains no `aliasMethod`. -/
  def Expr.hasAlias : Expr → Bool
    | .aliasMethod _ _ _ => true
    | .ivarWrite _ rhs => rhs.hasAlias
    | .seq e1 e2 => e1.hasAlias || e2.hasAlias
    | .branch c t e => c.hasAlias || t.hasAlias || e.hasAlias
    | .loop c b => c.hasAlias || b.hasAlias
    | .call recv _ args blk =>
        Expr.optHasAlias recv || Expr.listHasAlias args || Expr.optHasAlias blk
    | .singletonDef _ _ b => b.hasAlias
    | .singletonCall _ _ args => Expr.listHasAlias args
    | .mixin _ _ | .constAlias _ _ | .lit _ | .ivarRead _ | .havoc _ => false

  def Expr.optHasAlias : Option Expr → Bool
    | some e => e.hasAlias
    | none => false

  def Expr.listHasAlias : List Expr → Bool
    | [] => false
    | e :: es => e.hasAlias || Expr.listHasAlias es
end

/-- Decidable check that a program contains no `aliasMethod`. -/
def Program.hasAlias (p : Program) : Bool :=
  p.classes.any (fun cls => cls.methods.any (fun md => md.body.hasAlias)) ||
  p.topLevel.any Expr.hasAlias

mutual
  /-- Allowlist-only result type inference for a method body expression, with
  bounded recursion depth `fuel` (cycles are rejected when `fuel = 0`):
  - `.lit t` -> `some [t]`
  - `.ivarRead x` -> `inferIvarType exprTy reach sub p c x`
  - `.seq _ e2` -> result type of `e2`
  - `.branch _ t e` -> union of result types of `t` and `e`
  - `.call none m' _ none` -> recursive `inferResultTypeFuel` on same-class `m'`
  - all other expressions -> `none` (`untyped`). -/
  def inferExprResultTy (fuel : Nat) (exprTy : Expr → Option Ty) (reach sub : Reach)
      (p : Program) (c : ClassId) : Expr → Option (List Ty)
    | .lit t => some [t]
    | .ivarRead x => inferIvarType exprTy reach sub p c x
    | .seq _ e2 => inferExprResultTy fuel exprTy reach sub p c e2
    | .branch _ t e =>
        match inferExprResultTy fuel exprTy reach sub p c t,
              inferExprResultTy fuel exprTy reach sub p c e with
        | some ts1, some ts2 => some (ts1 ++ ts2)
        | _, _ => none
    | .call none m' [] none =>
        match fuel with
        | 0 => none
        | fuel' + 1 => inferResultTypeFuel fuel' exprTy reach sub p c m'
    | _ => none

  /-- Bounded-depth method return type inference. -/
  def inferResultTypeFuel (fuel : Nat) (exprTy : Expr → Option Ty) (reach sub : Reach)
      (p : Program) (c : ClassId) (m : MethodName) : Option (List Ty) :=
    if p.hasHavoc || p.hasAlias || c == "Class" || !p.reachClosed reach sub c then
      none
    else
      match p.uniqueMethodBody reach c m with
      | none => none
      | some body => inferExprResultTy fuel exprTy reach sub p c body
end

/-- Public method return type rule with fuel = `p.classes.length + 1` (rejects
recursive call cycles in v1). -/
def inferResultType (exprTy : Expr → Option Ty) (reach sub : Reach)
    (p : Program) (c : ClassId) (m : MethodName) : Option (List Ty) :=
  inferResultTypeFuel (p.classes.length + 1) exprTy reach sub p c m

/-- Combined state invariant for method return typing: every ivar typed by
`inferIvarType` satisfies `IvarInv`, and the method table is exact for `p`. -/
def ResultStateInv (p : Program) (reach sub : Reach) (exprTy : Expr → Option Ty)
    (c : ClassId) (s : State) : Prop :=
  s.methodsExact p ∧
  s.ancestorsWithin reach c ∧
  s.subWithin sub c ∧
  s.singletonsClean reach sub c ∧
  (∀ k, sub c k = true → reach c k = true) ∧
  (∀ target m body, s.singletonMethods target m = some body → body.hasAlias = false) ∧
  (∀ x txs, inferIvarType exprTy reach sub p c x = some txs →
    ∀ oid o, s.heap oid = some o → sub c o.klass = true → (o.ivars x).inUnion txs)

private theorem resultStateInv_to_ivarInv {p reach sub exprTy c s x txs}
    (hr : ResultStateInv p reach sub exprTy c s)
    (hx : inferIvarType exprTy reach sub p c x = some txs) :
    IvarInv p reach sub c x txs s := by
  refine ⟨hr.2.2.2.2.2.2 x txs hx, ?_, hr.2.1, hr.2.2.1, hr.2.2.2.1, hr.2.2.2.2.1⟩
  intro owner m body hmeth
  obtain ⟨cls, hcls, hname, md, hmd, _, hbody⟩ := hr.1 owner m body hmeth
  exact ⟨cls, hcls, hname, md, hmd, hbody⟩

private theorem prog_hasHavoc_false {p : Program} (h : p.hasHavoc = false) :
    (∀ cls ∈ p.classes, ∀ md ∈ cls.methods, md.body.hasHavoc = false) ∧
    (∀ e ∈ p.topLevel, e.hasHavoc = false) := by
  simp only [Program.hasHavoc, Bool.or_eq_false_iff, List.any_eq_false, Bool.not_eq_true] at h
  exact ⟨fun cls hcls md hmd => h.1 cls hcls md hmd, fun e he => h.2 e he⟩

private theorem prog_hasAlias_false {p : Program} (h : p.hasAlias = false) :
    (∀ cls ∈ p.classes, ∀ md ∈ cls.methods, md.body.hasAlias = false) ∧
    (∀ e ∈ p.topLevel, e.hasAlias = false) := by
  simp only [Program.hasAlias, Bool.or_eq_false_iff, List.any_eq_false, Bool.not_eq_true] at h
  exact ⟨fun cls hcls md hmd => h.1 cls hcls md hmd, fun e he => h.2 e he⟩

private theorem prog_reachClosed_true {p : Program} {reach sub : Reach} {c : ClassId}
    (h : p.reachClosed reach sub c = true) :
    sub c "Class" = false ∧
    sub c c = true ∧
    (∀ cls ∈ p.classes, ∀ md ∈ cls.methods, md.body.mixinsClosed reach sub c = true) ∧
    (∀ e ∈ p.topLevel, e.mixinsClosed reach sub c = true) := by
  simp only [Program.reachClosed, Bool.and_eq_true, List.all_eq_true, Bool.not_eq_true'] at h
  refine ⟨h.1.1.1.1.1.2, h.1.1.1.1.1.1.2, ?_, h.2⟩
  intro cls hcls md hmd
  exact (h.1.2 cls hcls).2 md hmd

private theorem methodsExact_of_eq {p : Program} {s1 s2 : State}
    (h : s2.methods = s1.methods) (hm : s1.methodsExact p) : s2.methodsExact p := by
  intro ow m bd hm'; rw [h] at hm'; exact hm ow m bd hm'

mutual
  private theorem eval_methods_eq {p self e s1 s2 out}
      (hnoAlias : p.hasAlias = false)
      (heNoAlias : e.hasAlias = false)
      (hmeth : s1.methodsExact p)
      (hsing : ∀ target m body, s1.singletonMethods target m = some body → body.hasAlias = false)
      (heval : Eval p self e s1 s2 out) :
      s2.methods = s1.methods ∧
      (∀ target m body, s2.singletonMethods target m = some body → body.hasAlias = false) := by
    have hpNA := (prog_hasAlias_false hnoAlias).1
    match heval with
    | .lit _ | .ivarRead _ | .mixin | .constAlias | .havoc => exact ⟨rfl, hsing⟩
    | .aliasMethod => simp [Expr.hasAlias] at heNoAlias
    | .singletonDef =>
      simp only [Expr.hasAlias] at heNoAlias
      refine ⟨rfl, ?_⟩
      intro t m b hb
      simp only [State.defineSingleton] at hb
      split at hb
      · cases hb; exact heNoAlias
      · exact hsing t m b hb
    | .ivarWrite hrhs =>
      simp only [Expr.hasAlias] at heNoAlias
      have ⟨hm1, hs1⟩ := eval_methods_eq hnoAlias heNoAlias hmeth hsing hrhs
      exact ⟨hm1, hs1⟩
    | .seq he1 he2 =>
      simp only [Expr.hasAlias, Bool.or_eq_false_iff] at heNoAlias
      obtain ⟨hm1, hs1⟩ := eval_methods_eq hnoAlias heNoAlias.1 hmeth hsing he1
      obtain ⟨hm2, hs2⟩ := eval_methods_eq hnoAlias heNoAlias.2 (methodsExact_of_eq hm1 hmeth) hs1 he2
      exact ⟨hm2.trans hm1, hs2⟩
    | .seqExhausted he1 =>
      simp only [Expr.hasAlias, Bool.or_eq_false_iff] at heNoAlias
      exact eval_methods_eq hnoAlias heNoAlias.1 hmeth hsing he1
    | .branchTrue hc ht =>
      simp only [Expr.hasAlias, Bool.or_eq_false_iff] at heNoAlias
      obtain ⟨hm1, hs1⟩ := eval_methods_eq hnoAlias heNoAlias.1.1 hmeth hsing hc
      obtain ⟨hm2, hs2⟩ := eval_methods_eq hnoAlias heNoAlias.1.2 (methodsExact_of_eq hm1 hmeth) hs1 ht
      exact ⟨hm2.trans hm1, hs2⟩
    | .branchFalse hc he =>
      simp only [Expr.hasAlias, Bool.or_eq_false_iff] at heNoAlias
      obtain ⟨hm1, hs1⟩ := eval_methods_eq hnoAlias heNoAlias.1.1 hmeth hsing hc
      obtain ⟨hm2, hs2⟩ := eval_methods_eq hnoAlias heNoAlias.2 (methodsExact_of_eq hm1 hmeth) hs1 he
      exact ⟨hm2.trans hm1, hs2⟩
    | .loopDone hc =>
      simp only [Expr.hasAlias, Bool.or_eq_false_iff] at heNoAlias
      exact eval_methods_eq hnoAlias heNoAlias.1 hmeth hsing hc
    | .loopStep hc hb hloop =>
      simp only [Expr.hasAlias, Bool.or_eq_false_iff] at heNoAlias
      obtain ⟨hm1, hs1⟩ := eval_methods_eq hnoAlias heNoAlias.1 hmeth hsing hc
      obtain ⟨hm2, hs2⟩ := eval_methods_eq hnoAlias heNoAlias.2 (methodsExact_of_eq hm1 hmeth) hs1 hb
      obtain ⟨hm3, hs3⟩ :=
        eval_methods_eq hnoAlias (by simp [Expr.hasAlias, heNoAlias.1, heNoAlias.2])
          (methodsExact_of_eq (hm2.trans hm1) hmeth) hs2 hloop
      exact ⟨hm3.trans (hm2.trans hm1), hs3⟩
    | .callRecv hrecv hargs hblk _ _ hm hbody =>
      simp only [Expr.hasAlias, Expr.optHasAlias, Bool.or_eq_false_iff] at heNoAlias
      obtain ⟨hm1, hs1⟩ := eval_methods_eq hnoAlias heNoAlias.1.1 hmeth hsing hrecv
      obtain ⟨hm2, hs2⟩ := evalList_methods_eq hnoAlias heNoAlias.1.2 (methodsExact_of_eq hm1 hmeth) hs1 hargs
      obtain ⟨hm3, hs3⟩ := evalOpt_methods_eq hnoAlias heNoAlias.2 (methodsExact_of_eq (hm2.trans hm1) hmeth) hs2 hblk
      have hmeth4 := methodsExact_of_eq (hm3.trans (hm2.trans hm1)) hmeth
      obtain ⟨cls, hcls, _, md, hmd, _, hbd⟩ := hmeth4 _ _ _ hm
      obtain ⟨hm4, hs4⟩ := eval_methods_eq hnoAlias (hbd ▸ hpNA cls hcls md hmd) hmeth4 hs3 hbody
      exact ⟨hm4.trans (hm3.trans (hm2.trans hm1)), hs4⟩
    | .callSelf hargs hblk _ _ hm hbody =>
      simp only [Expr.hasAlias, Expr.optHasAlias, Bool.or_eq_false_iff] at heNoAlias
      obtain ⟨hm1, hs1⟩ := evalList_methods_eq hnoAlias heNoAlias.1.2 hmeth hsing hargs
      obtain ⟨hm2, hs2⟩ := evalOpt_methods_eq hnoAlias heNoAlias.2 (methodsExact_of_eq hm1 hmeth) hs1 hblk
      have hmeth3 := methodsExact_of_eq (hm2.trans hm1) hmeth
      obtain ⟨cls, hcls, _, md, hmd, _, hbd⟩ := hmeth3 _ _ _ hm
      obtain ⟨hm3, hs3⟩ := eval_methods_eq hnoAlias (hbd ▸ hpNA cls hcls md hmd) hmeth3 hs2 hbody
      exact ⟨hm3.trans (hm2.trans hm1), hs3⟩
    | .singletonCall hargs _ _ hm hbody =>
      simp only [Expr.hasAlias] at heNoAlias
      obtain ⟨hm1, hs1⟩ := evalList_methods_eq hnoAlias heNoAlias hmeth hsing hargs
      obtain ⟨hm2, hs2⟩ := eval_methods_eq hnoAlias (hs1 _ _ _ hm) (methodsExact_of_eq hm1 hmeth) hs1 hbody
      exact ⟨hm2.trans hm1, hs2⟩

  private theorem evalList_methods_eq {p self es s1 s2 vs}
      (hnoAlias : p.hasAlias = false)
      (heNoAlias : Expr.listHasAlias es = false)
      (hmeth : s1.methodsExact p)
      (hsing : ∀ target m body, s1.singletonMethods target m = some body → body.hasAlias = false)
      (heval : EvalList p self es s1 s2 vs) :
      s2.methods = s1.methods ∧
      (∀ target m body, s2.singletonMethods target m = some body → body.hasAlias = false) := by
    match heval with
    | .nil => exact ⟨rfl, hsing⟩
    | .cons he hes =>
      simp only [Expr.listHasAlias, Bool.or_eq_false_iff] at heNoAlias
      obtain ⟨hm1, hs1⟩ := eval_methods_eq hnoAlias heNoAlias.1 hmeth hsing he
      obtain ⟨hm2, hs2⟩ := evalList_methods_eq hnoAlias heNoAlias.2 (methodsExact_of_eq hm1 hmeth) hs1 hes
      exact ⟨hm2.trans hm1, hs2⟩

  private theorem evalOpt_methods_eq {p self oe s1 s2 v}
      (hnoAlias : p.hasAlias = false)
      (heNoAlias : Expr.optHasAlias oe = false)
      (hmeth : s1.methodsExact p)
      (hsing : ∀ target m body, s1.singletonMethods target m = some body → body.hasAlias = false)
      (heval : EvalOpt p self oe s1 s2 v) :
      s2.methods = s1.methods ∧
      (∀ target m body, s2.singletonMethods target m = some body → body.hasAlias = false) := by
    match heval with
    | .none => exact ⟨rfl, hsing⟩
    | .some he =>
      simp only [Expr.optHasAlias] at heNoAlias
      exact eval_methods_eq hnoAlias heNoAlias hmeth hsing he
end

private theorem eval_preserves_resultStateInv {p reach sub exprTy c self e s1 s2 out}
    (hGamma : ExprTySound p reach sub c exprTy)
    (hnoHavoc : p.hasHavoc = false)
    (hnoAlias : p.hasAlias = false)
    (hrc : p.reachClosed reach sub c = true)
    (hinv : ResultStateInv p reach sub exprTy c s1)
    (heNoHavoc : e.hasHavoc = false)
    (heNoAlias : e.hasAlias = false)
    (heMC : e.mixinsClosed reach sub c = true)
    (hsub_writes : ∀ x rhs, rhs ∈ e.writesTo x → rhs ∈ p.writesReachable reach c x)
    (heval : Eval p self e s1 s2 out) :
    ResultStateInv p reach sub exprTy c s2 ∧ HeapClassStable s1 s2 ∧ out ≠ .exhausted := by
  obtain ⟨hmEq, hsing2⟩ := eval_methods_eq hnoAlias heNoAlias hinv.1 hinv.2.2.2.2.2.1 heval
  have hmeth2 : s2.methodsExact p := by
    intro ow m bd hm; rw [hmEq] at hm; exact hinv.1 ow m bd hm
  -- Instantiate go_eval with untyped to get structural preservation + HeapClassStable + out ≠ .exhausted.
  have hGammaTop : ExprTySound p reach sub c (fun _ => some Ty.untyped) := by
    intro _ _ _ _ _ _ _ _ h _ _
    cases h
    simp [Val.hasTy]
  have hpgTop : ProgGood p reach sub (fun _ => some Ty.untyped) c "" [Ty.untyped] := by
    refine ⟨(prog_reachClosed_true hrc).1, (prog_reachClosed_true hrc).2.1, ?_, ?_⟩
    · intro cls hcls md hmd
      exact ⟨(prog_hasHavoc_false hnoHavoc).1 cls hcls md hmd,
             (prog_reachClosed_true hrc).2.2.1 cls hcls md hmd⟩
    · intro _ _ _ _ _ _ _; exact ⟨Ty.untyped, List.Mem.head _, rfl⟩
  have hinvTop : IvarInv p reach sub c "" [Ty.untyped] s1 := by
    refine ⟨fun _ _ _ _ => ⟨Ty.untyped, List.Mem.head _, by simp [Val.hasTy]⟩, ?_,
            hinv.2.1, hinv.2.2.1, hinv.2.2.2.1, hinv.2.2.2.2.1⟩
    intro ow m bd hm
    obtain ⟨cls, hcls, hname, md, hmd, _, hbd⟩ := hinv.1 ow m bd hm
    exact ⟨cls, hcls, hname, md, hmd, hbd⟩
  have hwsTop : WritesSafe sub c "" [Ty.untyped] (fun _ => some Ty.untyped) self e s1 := by
    intro _ _ _ _ _; exact ⟨Ty.untyped, List.Mem.head _, rfl⟩
  obtain ⟨hinvTop2, hstab, _, hne⟩ :=
    go_eval hGammaTop hpgTop heval hinvTop heNoHavoc heMC hwsTop
  refine ⟨⟨hmeth2, hinvTop2.2.2.1, hinvTop2.2.2.2.1, hinvTop2.2.2.2.2.1, hinv.2.2.2.2.1, hsing2, ?_⟩, hstab, hne⟩
  intro x txs hx oid o ho hsubK
  have hx0 := hx
  simp only [inferIvarType, hnoHavoc, hrc, Bool.false_or, Bool.not_true, Bool.or_false] at hx
  split at hx
  · simp at hx
  · cases hmap : mapOption exprTy (p.writesReachable reach c x) with
    | none => simp [hmap] at hx
    | some ws =>
      simp only [hmap, Option.some.injEq] at hx
      subst hx
      have hpg : ProgGood p reach sub exprTy c x (Ty.nil :: ws) := by
        refine ⟨(prog_reachClosed_true hrc).1, (prog_reachClosed_true hrc).2.1, ?_, ?_⟩
        · intro cls hcls md hmd
          exact ⟨(prog_hasHavoc_false hnoHavoc).1 cls hcls md hmd,
                 (prog_reachClosed_true hrc).2.2.1 cls hcls md hmd⟩
        · intro cls hcls hrcCls md hmd rhs hrhs
          have hmem : rhs ∈ p.writesReachable reach c x := by
            simp only [Program.writesReachable, List.mem_append, List.mem_flatMap]
            left
            exact ⟨cls, List.mem_filter.mpr ⟨hcls, hrcCls⟩, md, hmd, hrhs⟩
          obtain ⟨t, ht, hft⟩ := mapOption_mem hmap rhs hmem
          exact ⟨t, List.Mem.tail _ ht, hft⟩
      have hws : WritesSafe sub c x (Ty.nil :: ws) exprTy self e s1 := by
        intro _ _ _ rhs hrhs
        obtain ⟨t, ht, hft⟩ := mapOption_mem hmap rhs (hsub_writes x rhs hrhs)
        exact ⟨t, List.Mem.tail _ ht, hft⟩
      obtain ⟨hinv2, _, _, _⟩ :=
        go_eval hGamma hpg heval (resultStateInv_to_ivarInv hinv hx0) heNoHavoc heMC hws
      exact hinv2.1 oid o ho hsubK

private theorem eval_exprResult_sound {fuel : Nat} {exprTy : Expr → Option Ty}
    {reach sub : Reach} {p : Program} {c : ClassId}
    (hGamma : ExprTySound p reach sub c exprTy)
    (hnoHavoc : p.hasHavoc = false)
    (hnoAlias : p.hasAlias = false)
    (hrc : p.reachClosed reach sub c = true)
    (e : Expr) {ts self o s1 s2 out}
    (hty : inferExprResultTy fuel exprTy reach sub p c e = some ts)
    (hnh : e.hasHavoc = false)
    (hna : e.hasAlias = false)
    (hmc : e.mixinsClosed reach sub c = true)
    (hwr : ∀ x rhs, rhs ∈ e.writesTo x → rhs ∈ p.writesReachable reach c x)
    (hinv : ResultStateInv p reach sub exprTy c s1)
    (ho : s1.heap self = some o)
    (hsub : sub c o.klass = true)
    (heval : Eval p self e s1 s2 out) :
    out ≠ .exhausted ∧ ∀ v, out = .val v → v.inUnion ts := by
  match e with
  | .lit t =>
    simp only [inferExprResultTy, Option.some.injEq] at hty
    subst hty
    cases heval with
    | lit hv =>
      refine ⟨by simp, ?_⟩
      intro v hvEq; cases hvEq
      exact ⟨t, List.Mem.head _, hv⟩
  | .ivarRead x =>
    simp only [inferExprResultTy] at hty
    cases heval with
    | ivarRead ho' =>
      rw [ho] at ho'; cases ho'
      refine ⟨by simp, ?_⟩
      intro v hvEq; cases hvEq
      exact hinv.2.2.2.2.2.2 x ts hty self o ho hsub
  | .seq e1 e2 =>
    simp only [inferExprResultTy] at hty
    simp only [Expr.hasHavoc, Bool.or_eq_false_iff] at hnh
    simp only [Expr.hasAlias, Bool.or_eq_false_iff] at hna
    simp only [Expr.mixinsClosed, Bool.and_eq_true] at hmc
    have hwr1 : ∀ x rhs, rhs ∈ e1.writesTo x → rhs ∈ p.writesReachable reach c x := by
      intro x rhs hr; exact hwr x rhs (by simp [Expr.writesTo, hr])
    have hwr2 : ∀ x rhs, rhs ∈ e2.writesTo x → rhs ∈ p.writesReachable reach c x := by
      intro x rhs hr; exact hwr x rhs (by simp [Expr.writesTo, hr])
    cases heval with
    | seq he1 he2 =>
      obtain ⟨hinv2, hstab, _⟩ :=
        eval_preserves_resultStateInv hGamma hnoHavoc hnoAlias hrc hinv hnh.1 hna.1 hmc.1 hwr1 he1
      obtain ⟨o2, ho2, hk2⟩ := hstab self o ho
      exact eval_exprResult_sound hGamma hnoHavoc hnoAlias hrc e2 hty hnh.2 hna.2 hmc.2 hwr2 hinv2 ho2 (hk2 ▸ hsub) he2
    | seqExhausted he1 =>
      obtain ⟨_, _, hne⟩ :=
        eval_preserves_resultStateInv hGamma hnoHavoc hnoAlias hrc hinv hnh.1 hna.1 hmc.1 hwr1 he1
      exact absurd rfl hne
  | .branch cond t e2 =>
    simp only [inferExprResultTy] at hty
    cases ht : inferExprResultTy fuel exprTy reach sub p c t with
    | none => simp [ht] at hty
    | some ts1 =>
      cases he : inferExprResultTy fuel exprTy reach sub p c e2 with
      | none => simp [ht, he] at hty
      | some ts2 =>
        simp only [ht, he, Option.some.injEq] at hty
        subst hty
        simp only [Expr.hasHavoc, Bool.or_eq_false_iff] at hnh
        simp only [Expr.hasAlias, Bool.or_eq_false_iff] at hna
        simp only [Expr.mixinsClosed, Bool.and_eq_true] at hmc
        have hwrC : ∀ x rhs, rhs ∈ cond.writesTo x → rhs ∈ p.writesReachable reach c x := by
          intro x rhs hr; exact hwr x rhs (by simp [Expr.writesTo, hr])
        have hwrT : ∀ x rhs, rhs ∈ t.writesTo x → rhs ∈ p.writesReachable reach c x := by
          intro x rhs hr; exact hwr x rhs (by simp [Expr.writesTo, hr])
        have hwrE : ∀ x rhs, rhs ∈ e2.writesTo x → rhs ∈ p.writesReachable reach c x := by
          intro x rhs hr; exact hwr x rhs (by simp [Expr.writesTo, hr])
        cases heval with
        | branchTrue hcond htEval =>
          obtain ⟨hinv2, hstab, _⟩ :=
            eval_preserves_resultStateInv hGamma hnoHavoc hnoAlias hrc hinv hnh.1.1 hna.1.1 hmc.1.1 hwrC hcond
          obtain ⟨o2, ho2, hk2⟩ := hstab self o ho
          obtain ⟨hne, hv⟩ :=
            eval_exprResult_sound hGamma hnoHavoc hnoAlias hrc t ht hnh.1.2 hna.1.2 hmc.1.2 hwrT hinv2 ho2 (hk2 ▸ hsub) htEval
          refine ⟨hne, fun v hveq => ?_⟩
          obtain ⟨ty, htyMem, hvt⟩ := hv v hveq
          exact ⟨ty, List.mem_append_left ts2 htyMem, hvt⟩
        | branchFalse hcond heEval =>
          obtain ⟨hinv2, hstab, _⟩ :=
            eval_preserves_resultStateInv hGamma hnoHavoc hnoAlias hrc hinv hnh.1.1 hna.1.1 hmc.1.1 hwrC hcond
          obtain ⟨o2, ho2, hk2⟩ := hstab self o ho
          obtain ⟨hne, hv⟩ :=
            eval_exprResult_sound hGamma hnoHavoc hnoAlias hrc e2 he hnh.2 hna.2 hmc.2 hwrE hinv2 ho2 (hk2 ▸ hsub) heEval
          refine ⟨hne, fun v hveq => ?_⟩
          obtain ⟨ty, htyMem, hvt⟩ := hv v hveq
          exact ⟨ty, List.mem_append_right ts1 htyMem, hvt⟩
  | .call recv m' args blk =>
    cases recv with
    | some _ => simp [inferExprResultTy] at hty
    | none =>
      cases args with
      | cons _ _ => simp [inferExprResultTy] at hty
      | nil =>
        cases blk with
        | some _ => simp [inferExprResultTy] at hty
        | none =>
          cases fuel with
          | zero => simp [inferExprResultTy] at hty
          | succ fuel' =>
            simp only [inferExprResultTy, inferResultTypeFuel, hnoHavoc, hnoAlias, hrc,
              Bool.false_or, Bool.not_true, Bool.or_false] at hty
            split at hty
            · simp at hty
            · cases hu : p.uniqueMethodBody reach c m' with
              | none => simp [hu] at hty
              | some ubody =>
                simp only [hu] at hty
                cases heval with
                | callSelf hargs hblk ho' hancM hmeth hbodyEval =>
                  cases hargs
                  cases hblk
                  rw [ho] at ho'; cases ho'
                  have hreachAnc : reach c _ = true :=
                    ancTrans_within hinv.2.1 hancM (hinv.2.2.2.2.1 _ hsub)
                  obtain ⟨cls, hcls, hclsName, md, hmd, hmdName, hmdBody⟩ := hinv.1 _ _ _ hmeth
                  obtain ⟨_, hbdEq⟩ :=
                    uniqueMethodBody_spec hu hreachAnc ⟨cls, hcls, hclsName, md, hmd, hmdName, hmdBody⟩
                  subst hbdEq
                  have hnhB := (prog_hasHavoc_false hnoHavoc).1 cls hcls md hmd
                  have hnaB := (prog_hasAlias_false hnoAlias).1 cls hcls md hmd
                  have hmcB := (prog_reachClosed_true hrc).2.2.1 cls hcls md hmd
                  have hwrB : ∀ x rhs, rhs ∈ md.body.writesTo x → rhs ∈ p.writesReachable reach c x := by
                    intro x rhs hr
                    simp only [Program.writesReachable, List.mem_append, List.mem_flatMap]
                    left
                    exact ⟨cls, List.mem_filter.mpr ⟨hcls, hclsName.symm ▸ hreachAnc⟩, md, hmd, hr⟩
                  rw [← hmdBody] at hty hbodyEval
                  exact eval_exprResult_sound (fuel := fuel') hGamma hnoHavoc hnoAlias hrc
                    md.body hty hnhB hnaB hmcB hwrB hinv ho hsub hbodyEval
  | .ivarWrite _ _ | .loop _ _ | .mixin _ _ | .singletonDef _ _ _ | .singletonCall _ _ _
  | .constAlias _ _ | .aliasMethod _ _ _ | .havoc _ =>
    simp [inferExprResultTy] at hty
termination_by (fuel, sizeOf e)

/-- Soundness of `inferResultType`:
if `inferResultType exprTy reach sub p c m = some ts`, then for any object `o`
whose class has `c` as a transitive ancestor (`AncTrans s1.ancestors o.klass c`),
calling `o.m(...)` (dispatching to any ancestor `anc` with `s1.methods anc m = some body`)
never reaches `.exhausted`, and if it returns `.val v`, then `v.inUnion ts`. -/
theorem inferResultType_sound {exprTy reach sub p c m ts}
    (hinfer : inferResultType exprTy reach sub p c m = some ts)
    (hGamma : ExprTySound p reach sub c exprTy)
    {oid o anc body s1 s2 out}
    (hinv : ResultStateInv p reach sub exprTy c s1)
    (ho : s1.heap oid = some o)
    (hancC : AncTrans s1.ancestors o.klass c)
    (hancM : AncTrans s1.ancestors o.klass anc)
    (hmeth : s1.methods anc m = some body)
    (heval : Eval p oid body s1 s2 out) :
    out ≠ .exhausted ∧ ∀ v, out = .val v → v.inUnion ts := by
  simp only [inferResultType, inferResultTypeFuel] at hinfer
  split at hinfer
  · simp at hinfer
  · rename_i hcond
    simp only [Bool.or_eq_true, Bool.not_eq_true', not_or, Bool.not_eq_true, Bool.not_eq_false] at hcond
    obtain ⟨⟨⟨hnoHavoc, hnoAlias⟩, _⟩, hrc⟩ := hcond
    have hsubSelf : sub c c = true := (prog_reachClosed_true hrc).2.1
    have hsub : sub c o.klass = true := ancTrans_sub hinv.2.2.1 hancC hsubSelf
    have hreachAnc : reach c anc = true :=
      ancTrans_within hinv.2.1 hancM (hinv.2.2.2.2.1 _ hsub)
    cases hu : p.uniqueMethodBody reach c m with
    | none => simp [hu] at hinfer
    | some ubody =>
      simp only [hu] at hinfer
      obtain ⟨cls, hcls, hclsName, md, hmd, hmdName, hmdBody⟩ := hinv.1 anc m body hmeth
      obtain ⟨_, hbdEq⟩ :=
        uniqueMethodBody_spec hu hreachAnc ⟨cls, hcls, hclsName, md, hmd, hmdName, hmdBody⟩
      subst hbdEq
      have hnhB := (prog_hasHavoc_false hnoHavoc).1 cls hcls md hmd
      have hnaB := (prog_hasAlias_false hnoAlias).1 cls hcls md hmd
      have hmcB := (prog_reachClosed_true hrc).2.2.1 cls hcls md hmd
      have hwrB : ∀ x rhs, rhs ∈ md.body.writesTo x → rhs ∈ p.writesReachable reach c x := by
        intro x rhs hr
        simp only [Program.writesReachable, List.mem_append, List.mem_flatMap]
        left
        exact ⟨cls, List.mem_filter.mpr ⟨hcls, hclsName.symm ▸ hreachAnc⟩, md, hmd, hr⟩
      rw [← hmdBody] at hinfer heval
      exact eval_exprResult_sound hGamma hnoHavoc hnoAlias hrc
        md.body hinfer hnhB hnaB hmcB hwrB hinv ho hsub heval

#print axioms inferIvarType_sound
#print axioms inferResultType_sound
#print axioms havoc_refuses
#print axioms havoc_yields_exhausted

end Sigfactory.CoreRuby
