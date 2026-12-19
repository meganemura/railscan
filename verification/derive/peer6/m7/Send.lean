import NoReturn
open Body
namespace Send

-- Standard dispatch and the overload are premises, never inferred from
-- the method name alone. Object membership is interpreted in the post-heap.
inductive Kind where
  | boolean | integer | text | yes | instance (name : String)
  | optional (inner : Kind)
  deriving Repr

def Kind.holds (member : Map → V → String → Prop) (heap : Map) (v : V) : Kind → Prop
  | .boolean => ∃ b, v = .bool b
  | .integer => ∃ n, v = .num n
  | .text => ∃ s, v = .str s
  | .yes => v = .bool true
  | .instance name => member heap v name
  | .optional k => v = .null ∨ Kind.holds member heap v k

def decode (t : String) : Option Kind :=
  if t == "bool" then some .boolean
  else if t == "::Integer" || t == "0 | ::Integer" then some .integer
  else if t == "::String" || t == "\"\" | ::String" then some .text
  else if t == "true" then some .yes
  else if t == "::String | nil" then some (.optional .text)
  else if t == "::Integer | nil" then some (.optional .integer)
  else if t == "::Keystore | nil" then some (.optional (.instance "::Keystore"))
  else if t == "::Comment | nil" then some (.optional (.instance "::Comment"))
  else if ["::ActionController::Parameters","::Comment","::Domain","::ModNote",
    "::Origin","::ShortId::CandidateId","::ActiveSupport::SafeBuffer","::Story",
    "::Story::ActiveRecord_Relation","::Vote::ActiveRecord_Relation","::User"].contains t
    then some (.instance t)
  else none

def supports (m : String) : Kind → Bool
  | .boolean => ["==","banned_at?","exists?",">=","!",">","disabled_invite_at?",
      "present?","blank?","update_column"].contains m
  | .integer => ["/","count","touch_all","*","to_i"].contains m
  | .text => ["render","join","+","to_s","downcase","<<"].contains m
  | .yes => m == "save!"
  | .instance "::ActionController::Parameters" => ["merge","permit","expect"].contains m
  | .instance "::ModNote" => m == "create"
  | .instance "::ActiveSupport::SafeBuffer" => m == "html_safe"
  | .instance "::ShortId::CandidateId" => m == "new"
  | .instance "::Story::ActiveRecord_Relation" | .instance "::Vote::ActiveRecord_Relation" => m == "order"
  | .instance _ => m == "find_by!"
  | .optional .text => m == "username"
  | .optional .integer => m == "pick"
  | .optional (.instance _) => m == "find_by"
  | _ => false

def Contract (w : World) (key : String) (kind : Kind) (member : Map → V → String → Prop) :=
  ∀ recv argv before after v, w.send key recv argv before = some (.ok v,after) →
    kind.holds member after v

def denotes (member : Map → V → String → Prop) (ty : String) (heap : Map) (v : V) :=
  ∃ kind, decode ty = some kind ∧ kind.holds member heap v

theorem bound (typed : decode ty = some kind)
    (api : Contract w k kind member) (no : Terminal.NoRet w s r args)
    (run : Allows w fuel (Terminal.direct k r args) s (.normal v) post) :
    denotes member ty post.heap v := by
  obtain ⟨recv,argv,before,ok⟩ := Terminal.terminal no run
  exact ⟨kind,typed,api recv argv before _ _ ok⟩
#print axioms bound

structure Row where
  line : Nat
  key : String
  method : String
  ir : Expr
  ty : String
  deriving Lean.FromJson

def site : Expr → Option String
  | .node "seq" "" [.node "call" k (_::_)] => some k
  | _ => none

def check (r : Row) : Bool :=
  site r.ir == some r.key && (r.key.splitOn ":")[3]? == some r.method &&
    ((decode r.ty).map (supports r.method)).getD false

theorem directShape (ok : check row = true) :
    ∃ r args kind, row.ir = Terminal.direct row.key r args ∧
      decode row.ty = some kind ∧ supports row.method kind = true := by
  rcases row with ⟨line,key,method,expr,ty⟩
  dsimp only
  simp [check] at ok
  have h := ok.1.1
  unfold site at h
  split at h <;> cases h
  cases d : decode ty with
  | none => simp [d] at ok
  | some kind =>
    simp [d] at ok
    exact ⟨_,_,kind,rfl,rfl,ok.2⟩
#print axioms directShape
theorem checked (ok : check row = true)
    (dispatch : ∀ kind, decode row.ty = some kind → supports row.method kind = true →
      Contract w row.key kind member)
    (early : ∀ r args, row.ir = Terminal.direct row.key r args → Terminal.NoRet w s r args)
    (run : Allows w fuel row.ir s (.normal v) post) :
    denotes member row.ty post.heap v := by
  obtain ⟨r,args,kind,h,typed,api⟩ := directShape ok
  rw [h] at run
  exact bound typed (dispatch kind typed api) (early r args h) run
#print axioms checked

theorem checkedClean (ok : check row = true)
    (clean : NoReturn.safeSite row.ir = true)
    (dispatch : ∀ kind, decode row.ty = some kind → supports row.method kind = true →
      Contract w row.key kind member)
    (run : Allows w fuel row.ir s (.normal v) post) :
    denotes member row.ty post.heap v := by
  apply checked ok dispatch _ run
  intro r args h
  rw [h] at clean
  exact NoReturn.eliminate clean
#print axioms checkedClean
end Send

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Send.Row))
  let kept := rows.filter Send.check
  let rejected := (rows.filter (fun r => !Send.check r)).map (·.line)
  unless rows.length == 79 && (rows.map (·.line)).eraseDups.length == 79 &&
      rejected == [250,396,1120] do throw (IO.userError "frontier changed")
  for r in kept do
    if Send.check {r with ty := "untyped"} || Send.check {r with key := r.key ++ "!"} then
      throw (IO.userError "mutation accepted")
  let clean := kept.filter (fun r => NoReturn.safeSite r.ir)
  IO.println s!"clean={clean.length}, residual={((kept.filter fun r => !NoReturn.safeSite r.ir).map (·.line))}"
  IO.println (kept.map (·.line))
  IO.println rejected
