import Lean.Data.Json
namespace TagBuffer

structure Link where
  host : String
  owner : String
  name : String
  tag : String
  prior : String
  decoded : String
  deriving Lean.FromJson

def pinned : List (String × String × String) :=
  [("::InvitationsHelper","button_to_copy_to_clipboard","button"),
   ("::InvitationsHelper","web_share_button","button"),
   ("::LeavesHelper","leaf_item_tag","li"), ("::LeavesHelper","leaf_nav_tag","nav"),
   ("::ActionText::TagHelper","markdown_area","house_md"),
   ("::ActionText::TagHelper","house_toolbar","house_md_toolbar"),
   ("::ActionText::TagHelper","house_toolbar_button","button"),
   ("::ActionText::TagHelper","house_toolbar_file_upload_button","label")]

def buffer := "::ActiveSupport::SafeBuffer"
def check (l : Link) :=
  pinned.contains (l.owner,l.name,l.tag) &&
  (l.host == l.owner || l.host.endsWith "::_View") &&
  l.prior.endsWith " -> ::String" &&
  l.decoded == (l.prior.dropEnd 8).toString ++ buffer

inductive Value where
  | string (s : String)
  | safe (s : String)
  | other

inductive Op where
  | interpolate | freeze | mark

inductive Step : Op → Value → Value → Prop where
  | text : Step .interpolate v (.string s)
  | frozen : Step .freeze (.string s) (.string s)
  | html : Step .mark (.string s) (.safe s)

inductive Run : List Op → Value → Value → Prop where
  | done : Run [] v v
  | more : Step op v w → Run ops w z → Run (op :: ops) v z

inductive Finish : Bool → Value → Value → Prop where
  | regular : Run [.interpolate,.freeze,.mark] input v → Finish true input v
  | escape : Finish false input v

def denotes (l : Link) (v : Value) :=
  l.decoded = (l.prior.dropEnd 8).toString ++ buffer ∧ ∃ s, v = .safe s

theorem normal (ok : check l = true) (run : Finish true input v) : denotes l v := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  refine ⟨ok.2,?_⟩
  cases run with
  | regular r =>
    cases r with
    | more _ r =>
      cases r with
      | more _ r =>
        cases r with
        | more step stop =>
          cases step
          cases stop
          exact ⟨_,rfl⟩

example : Finish false .other .other := .escape

-- A key here is a final emitted spelling, after projection and omissions.
def uniqueNames (fields : List (String × String)) :=
  (fields.map Prod.fst).Nodup

theorem unambiguous (h : uniqueNames fields)
    (left : (k,a) ∈ fields) (right : (k,b) ∈ fields) : a = b := by
  induction fields with
  | nil => simp at left
  | cons x xs ih =>
    simp only [uniqueNames,List.map_cons,List.nodup_cons] at h
    rcases List.mem_cons.mp left with e | l <;>
      rcases List.mem_cons.mp right with f | r
    · exact congrArg Prod.snd (e.trans f.symm)
    · subst x
      exact False.elim (h.1 (List.mem_map.mpr ⟨_,r,rfl⟩))
    · subst x
      exact False.elim (h.1 (List.mem_map.mpr ⟨_,l,rfl⟩))
    · exact ih h.2 l r
#print axioms normal
#print axioms unambiguous
end TagBuffer

open TagBuffer
def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Link))
  unless rows.length == 124 && rows.all check &&
    (rows.map fun r => (r.host,r.name)).eraseDups.length == 124 &&
    pinned.all (fun x => rows.any fun r => r.host == r.owner && (r.owner,r.name,r.tag) == x) do
    throw (IO.userError "links")
  for r in rows do
    if check {r with decoded := r.prior} || check {r with tag := "unknown"} then
      throw (IO.userError "mutation")
  IO.println "124 links, 248 rejected changes"
  let attrs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (args.drop 1).head!) >>= Lean.fromJson? (α := List (List (String × String))))
  let flags := attrs.map fun fs => decide (fs.map Prod.fst).Nodup
  unless flags == [false,false,false,true,true] do throw (IO.userError "keys")
  IO.println (Lean.toJson flags).compress
