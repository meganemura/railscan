import RawViewsCore
import EditorOptions
open EditorOptions
namespace EditorReadback

def record :=
  "{ ?name: ::String, ?value: ::String, ?class: ::String, ?data: ::Hash[::Symbol, ::String] }"

def inputs := "(::String name, ?::String? value, ?" ++ record ++ " options"
def signature := inputs ++ ") ?{ () -> untyped } -> ::String"

structure Args where
  name : Val
  value : Option Val
  fields : DataMap
  data : DataMap

def typed (a : Args) :=
  Text a.name ∧ Optional (a.value.getD .nil) ∧ AllText a.fields ∧ AllText a.data

def projection (a : Args) : Options :=
  ⟨(a.fields "name").getD .nil, (a.fields "value").getD .nil, (a.fields "class").getD .nil,
    (a.data "direct_upload_url").getD .nil, (a.data "blob_url_template").getD .nil⟩

theorem lookup (h : AllText m) : Optional ((m k).getD .nil) := by
  cases e : m k with
  | none => exact .inl rfl
  | some v => exact .inr (h _ _ e)

theorem inputsReady (h : typed a) : Accept (projection a) :=
  ⟨lookup h.2.2.1,lookup h.2.2.1,lookup h.2.2.1,lookup h.2.2.2,lookup h.2.2.2⟩

def writes (m : DataMap) (upload : Option String) (blob : String) :=
  let u := match upload with
    | none => m
    | some url => insert m "direct_upload_url" url
  insert u "blob_url_template" blob

theorem normalAndPreserved {render : Options → Val → Prop}
    (h : typed a) (conversion : Optional converted)
    (api : ∀ o v, Ready o → render o v → Text v)
    (run : render (prepare (projection a) a.name (a.value.getD .nil) converted upload blob) value) :
    Text value ∧ AllText (writes a.data upload blob) := by
  refine ⟨normal (inputsReady h) h.1 h.2.1 conversion api run,?_⟩
  unfold writes
  apply aliasSafe
  cases upload with
  | none => exact h.2.2.2
  | some u => exact aliasSafe h.2.2.2

-- A Ruby Hash default can differ from the projection of a missing entry.
example : AllText (fun _ => none) ∧ ¬ Text (fallback (.flag true) (.str "url")) := by
  simp [AllText,Text,fallback]

def classify (raw : String) : Nat := Id.run do
  if raw == signature then return 2
  let some (args,_,res) := RawViews.splitSig raw | return 0
  let some schema := ReadFormals.parse (args ++ ") ?{ (?) -> untyped } -> " ++ res) | return 0
  return if schema.rest == some "untyped" then 1 else 3
#print axioms normalAndPreserved
-- Partial map of present entries, plus a stable non-mutating Hash default.
def observe (m : DataMap) (d : Option String) : DataMap :=
  fun k => (m k).orElse fun _ => d.map Val.str

def store (m : DataMap) (d : Option String) (k v : String) :=
  if d.isSome then m else insert m k v

theorem observeText (h : AllText m) : AllText (observe m d) := by
  intro k v eq
  cases hm : m k with
  | some x =>
    have hx : x = v := by simpa [observe,hm] using eq
    exact hx ▸ h k x hm
  | none =>
    cases d with
    | none => simp [observe,hm] at eq
    | some s => exact ⟨s,by simpa [observe,hm] using eq.symm⟩

theorem simulate (m : DataMap) (d : Option String) (k v : String) :
    observe (store m d k v) d = insert (observe m d) k v := by
  funext j
  cases d with
  | none => simp [store,observe,EditorOptions.insert]
  | some s =>
    by_cases same : j = k
    · subst j
      cases h : m k <;> simp [store,observe,EditorOptions.insert,h]
    · simp [store,observe,EditorOptions.insert,same]

def physical (m : DataMap) (d upload : Option String) (blob : String) :=
  let u := match upload with
    | none => m
    | some url => store m d "direct_upload_url" url
  store u d "blob_url_template" blob

theorem withDefault (h : typed a) (d upload : Option String) (blob : String) :
    Accept (projection {a with data := observe a.data d}) ∧
    observe (physical a.data d upload blob) d = writes (observe a.data d) upload blob ∧
    AllText (physical a.data d upload blob) := by
  refine ⟨inputsReady ⟨h.1,h.2.1,h.2.2.1,observeText h.2.2.2⟩,?_,?_⟩
  · cases upload <;> simp [physical,writes,simulate]
  · cases d with
    | some s => cases upload <;> simpa [physical,store] using h.2.2.2
    | none =>
      cases upload with
      | none => exact aliasSafe h.2.2.2
      | some u => exact aliasSafe (aliasSafe h.2.2.2)
#print axioms withDefault
end EditorReadback
open EditorReadback
def main (args : List String) : IO Unit := do
  let (f,_,_,map) ← RawViews.load args
  let mut groups := []
  for (r,e) in f.rows.zip f.decoded do
    if r.proj.query.isSome then
      let raw := map.getD e.key ""
      let k := classify raw
      if k == 2 then
        let .ok [_,name,_] := Lean.Json.parse e.key >>= Lean.fromJson? (α := List String) |
          throw (IO.userError "key")
        unless ["rich_textarea_tag","rich_text_area_tag"].contains name &&
            RawViews.result raw == some ["text","safe"] do throw (IO.userError "alias")
      groups := k :: groups
  IO.println ([0,1,2,3].map groups.count)
  unless [0,1,2,3].map groups.count == [14,72,30,367] do throw (IO.userError "profile drift")
