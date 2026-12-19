import JsonLife
import ForwardKeys
import RoleState
namespace MarkdownPath
open Body

-- A normal leaf read has a receiver. FormBuilder preserves model
-- identity when no model or object override is supplied.
inductive Entry (types : List String) (k : String) : Prop where
  | form {s t : RoleState.State} :
    RoleState.Good types s → RoleState.Trace types s t →
    t.target = some k → Entry types k

theorem receiver {types k} (e : Entry types k) : k ∈ types := by
  cases e with
  | form ok run target => exact (RoleState.after ok run).1.2 k target

-- No content read on a supplied non-nil value. Otherwise the app
-- helper requires reflection and a successful content dispatch.
inductive Reach (known : List (String × String)) (klass attr : String)
    (value : V) : Prop where
  | override : value ≠ .null → Reach known klass attr value
  | body : (klass,attr) ∈ known → Reach known klass attr value

def eligible (types : List String) (known : List (String × String)) :=
  types.filter (fun c => decide ((c,"body") ∈ known))

theorem upload {types known k kw toolbar css required focus}
    (e : Entry types k)
    (args : List.Perm kw (ForwardKeys.form toolbar css required focus))
    (reached : Reach known k "body" (Body.read kw "value")) :
    k ∈ eligible types known := by
  have absent := ForwardKeys.absent (ForwardKeys.permuted args)
  cases reached with
  | override ne => exact False.elim (ne absent)
  | body found =>
    exact List.mem_filter.mpr ⟨receiver e,decide_eq_true found⟩

-- The page new action assigns @leafable. The template reads @page.
-- Without another binding there is no normal dispatch of nil.leaf.
theorem noNew (initial : Body.Map) (fresh : Body.read initial "@page" = .null)
    (value : V) (id : Nat) :
    Body.read (Body.write initial "@leafable" value) "@page" ≠ .obj id := by
  rw [JsonLife.other (by decide),fresh]
  intro h; cases h

example : Reach [("Page","body")] "Picture" "body" (.str "override") :=
  .override (by intro h; contradiction)

example : "Picture" ∉ eligible ["Page","Picture"] [("Page","body")] := by decide
#print axioms upload
end MarkdownPath

namespace MarkdownPath
open Body

-- The branch executes content.to_s before the upload call. Even an
-- unrelated public_send result is opaque. Missing reflection returns nil.
def safe (known : List (String × String)) (k a : String) (sent : V) :=
  if (k,a) ∈ known then sent else V.null

inductive Prefix (known : List (String × String)) (k a : String)
    (content : V → Prop) : V → Prop where
  | skip : v ≠ .null → Prefix known k a content v
  | read : content (safe known k a sent) → Prefix known k a content .null

theorem reflect {known k a content value}
    (miss : ¬ content V.null)
    (step : Prefix known k a content value) : Reach known k a value := by
  cases step with
  | skip ne => exact .override ne
  | read call =>
    apply Reach.body
    by_cases h : (k,a) ∈ known
    · exact h
    simp [safe,h] at call
    exact False.elim (miss call)

theorem filtered {types known k kw toolbar css required focus content}
    (e : Entry types k)
    (args : List.Perm kw (ForwardKeys.form toolbar css required focus))
    (miss : ¬ content V.null)
    (step : Prefix known k "body" content (Body.read kw "value")) :
    k ∈ eligible types known :=
  upload e args (reflect miss step)

example : Prefix [] "Picture" "body" (fun _ => True) .null :=
  .read (sent:=.null) trivial
#print axioms filtered
end MarkdownPath
