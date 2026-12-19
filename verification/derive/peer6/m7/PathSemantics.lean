import LbReaders
namespace PathSemantics
open LbReaders

-- Only normal results of the named APIs under the input and stability contracts.
inductive Value where
  | nil
  | str (s : String)
  | user (identity : Nat)
  | num (id : Int)
  | tags (identities : List Nat)
  | yes
  | parsed (tree : Tree)
  | vote (value : Int)
  | reasoned (value : Int) (reason : String)
  | row (identity : Nat)
  | votes (ids : List Nat)
  | replies (entries : List (Option Int × Bool))
  | predicate (value : Bool)
  | mail (identity : Nat)

def tag : Value → String
  | .nil => "nil"
  | .str _ => "::String"
  | .user _ => "::User"
  | .num _ => "::Integer"
  | .tags _ => "::Array[::Tag]"
  | .vote _ => "{ vote: ::Integer }"
  | .reasoned _ _ => "{ vote: ::Integer, reason: ::String }"
  | .row _ => "::Vote"
  | .yes => "true"
  | .parsed _ => render grammar
  | .votes _ => "::Array[::Vote]"
  | .replies _ => "::Hash[::Integer | nil, bool]"
  | .predicate _ => "bool"
  | .mail _ => "::ModMail"

inductive Result : String → Value → Prop where
  | missing : Result "textParam" .nil
  | text : Result "textParam" (.str s)
  | ip : Result "remoteIp" (.str s)
  | noIp : Result "remoteIp" .nil
  | literal : Result "literalText" (.str s)
  | auth : Result "sessionUser" (.user i)
  | guest : Result "sessionUser" .nil
  | persisted : Result "userId" (.num n)
  | unsaved : Result "userId" .nil
  | materialize : Result "tagArray" (.tags ids)
  | flag : Result "true" .yes
  | clear : Result "nil" .nil
  | parsed : Parse grammar t → Result "parser" (.parsed t)
  | grouped : Result "groupIndex" (.votes ids)
  | absentGroup : Result "groupIndex" .nil
  | lookup : Result "keyTest" (.predicate b)
  | mapResult : Result "replyMap" (.replies entries)
  | literalVote : Result "voteLiteral" (.vote 1)
  | indexed : Result "voteIndex" (.reasoned n s)
  | missingVote : Result "voteIndex" .nil
  | first : Result "firstVote" (.row i)
  | noFirst : Result "firstVote" .nil
  | created : Result "createdMail" (.mail i)

theorem rule (h : Result w.kind v) (ok : payload slots w = some ts) : tag v ∈ ts := by
  generalize eq : Write.kind w = k at h
  cases h <;> simp [payload,eq] at ok <;> subst ts <;> simp [tag]

inductive Run (f : Field) : List Write → Value → Prop where
  | blank : f.writes.any Write.init = false → Run f [] .nil
  | init : w ∈ f.writes → w.init = true → Result w.kind v → Run f [w] v
  | store : Run f log old → w ∈ f.writes → Result w.kind v → Run f (w :: log) v

theorem normal (ok : derive closed slots env f = some ts) (run : Run f log v) :
    tag v ∈ ts := by
  apply LbReaders.sound ok
  cases run with
  | blank h => exact .absent (.inl h)
  | init mem _ r | store _ mem r =>
    obtain ⟨_,eq,_⟩ := emitted ok
    obtain ⟨xs,_,p⟩ := hasPayload eq mem
    exact .stored mem p (rule r p)

theorem invalidate (mem : w ∈ f.writes) (cut : w.kind = "unknown") :
    derive closed slots env f = none := by
  cases h : derive closed slots env f with
  | none => rfl
  | some ts =>
    obtain ⟨_,eq,_⟩ := emitted h
    obtain ⟨xs,_,p⟩ := hasPayload eq mem
    simp [payload,cut] at p

#print axioms normal
#print axioms invalidate
end PathSemantics

namespace PathSemantics
open LbReaders
def admissible (w : Write) : Bool :=
  ["textParam","remoteIp","literalText","sessionUser","userId","tagArray","true","nil","groupIndex","keyTest","replyMap","createdMail","voteLiteral","voteIndex","firstVote","parser"].contains w.kind

theorem inhabitedRule (h : admissible w = true) : ∃ v, Result w.kind v := by
  simp [admissible] at h
  rcases h with k|k|k|k|k|k|k|k|k|k|k|k|k|k|k|k <;> rw [k]
  · exact ⟨_,.missing⟩
  · exact ⟨_,.noIp⟩
  · exact ⟨_,.literal (s := "")⟩
  · exact ⟨_,.guest⟩
  · exact ⟨_,.unsaved⟩
  · exact ⟨_,.materialize (ids := [])⟩
  · exact ⟨_,.flag⟩
  · exact ⟨_,.clear⟩
  · exact ⟨_,.absentGroup⟩
  · exact ⟨_,.lookup (b := false)⟩
  · exact ⟨_,.mapResult (entries := [])⟩
  · exact ⟨_,.created (i := 0)⟩

  · exact ⟨_,.literalVote⟩
  · exact ⟨_,.missingVote⟩
  · exact ⟨_,.noFirst⟩
  · exact ⟨_,.parsed .empty⟩

def falsy : Value → Bool
  | .nil | .predicate false => true
  | _ => false

-- The RHS normal result is required only when the getter is falsy.
theorem guarded (ok : derive closed slots env f = some ts)
    (before : Run f log old) (mem : w ∈ f.writes)
    (rhs : falsy old = true → Result w.kind v) :
    tag (if falsy old then v else old) ∈ ts := by
  split
  · next h => exact normal ok (.store before mem (rhs h))
  · exact normal ok before

structure VoteRow where
  comment : Option Int
  score : Int
  reason : String

def lookupVote (id : Int) (rows : List VoteRow) : Value :=
  match rows.reverse.find? (fun r => r.comment == some id) with
  | none => .nil
  | some r => .reasoned r.score r.reason

theorem lookupResult (id : Int) (rows : List VoteRow) :
    Result "voteIndex" (lookupVote id rows) := by
  unfold lookupVote
  split
  · exact .missingVote
  · exact .indexed

#print axioms guarded
#print axioms lookupResult
abbrev Memo := Option Int → Value
def assign (m : Memo) (r : VoteRow) : Memo :=
  fun key => if key == r.comment then .reasoned r.score r.reason else m key

theorem lastWrite (id : Int) (rows : List VoteRow) (m : Memo) :
    rows.foldl assign m (some id) =
      match rows.reverse.find? (fun r => r.comment == some id) with
      | none => m (some id)
      | some r => .reasoned r.score r.reason := by
  induction rows generalizing m with
  | nil => rfl
  | cons r rs ih =>
    rw [List.foldl_cons,ih,List.reverse_cons,List.find?_append]
    cases e : rs.reverse.find? (fun x => x.comment == some id) with
    | some x => rfl
    | none =>
      by_cases h : r.comment = some id
      · simp [assign,h]
      · simp [assign,h,Ne.symm h]

theorem hydrateVote (id : Int) (rows : List VoteRow) :
    Result "voteIndex" (rows.foldl assign (fun _ => .nil) (some id)) := by
  rw [lastWrite]
  exact lookupResult id rows
#print axioms hydrateVote

theorem hydrateSound (ok : derive closed slots env f = some ts)
    (before : Run f log old) (mem : w ∈ f.writes) (kind : w.kind = "voteIndex")
    (rows : List VoteRow) (id : Int) :
    tag (if falsy old then rows.foldl assign (fun _ => .nil) (some id) else old) ∈ ts := by
  apply guarded ok before mem
  intro _
  rw [kind]
  exact hydrateVote id rows
#print axioms hydrateSound

theorem parsedNormal (ok : derive closed slots env f = some ts)
    (mem : w ∈ f.writes) (kind : w.kind = "parser") (init : w.init = true)
    (tree : Parse grammar t) : accepts grammar t ∧ render grammar ∈ ts := by
  refine ⟨parseSound tree, ?_⟩
  have result : Result w.kind (.parsed t) := by rw [kind]; exact .parsed tree
  exact normal ok (.init mem init result)
#print axioms parsedNormal

theorem nonemptyRun (h : f.writes.all admissible = true) : ∃ log v, Run f log v := by
  cases eq : f.writes.any Write.init with
  | false => exact ⟨_,_,.blank eq⟩
  | true =>
    obtain ⟨w,mem,init⟩ := List.any_eq_true.mp eq
    obtain ⟨v,r⟩ := inhabitedRule (List.all_eq_true.mp h w mem)
    exact ⟨_,_,.init mem init r⟩
#print axioms nonemptyRun
end PathSemantics
open LbReaders PathSemantics
def main (args : List String) : IO Unit := do
  let fields ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Field))
  let slots ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := Slots))
  for f in fields do
    if f.writes.all admissible then
      if let some _ := derive true slots ⟨false,true,false⟩ f then
        IO.println (f.owner ++ "#" ++ f.name)
