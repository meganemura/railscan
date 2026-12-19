namespace EditorOptions

inductive Val where
  | nil | flag (b : Bool) | str (s : String) | other
  deriving DecidableEq

def Text (v : Val) := ∃ s, v = .str s
def Optional (v : Val) := v = .nil ∨ Text v
def fallback (old fresh : Val) :=
  match old with
  | .nil | .flag false => fresh
  | x => x

theorem choose {x y} (old : Optional x) (fresh : Text y) :
    Text (fallback x y) := by
  rcases old with rfl | ⟨s,rfl⟩
  · exact fresh
  · exact ⟨s,rfl⟩

theorem maybe {x y} (old : Optional x) (fresh : Optional y) :
    Optional (fallback x y) := by
  rcases old with rfl | ⟨s,rfl⟩
  · exact fresh
  · exact .inr ⟨s,rfl⟩

-- Projection after key normalization. An omitted data hash starts empty.
structure Options where
  name : Val
  value : Val
  css : Val
  upload : Val
  blob : Val

def Accept (o : Options) := Optional o.name ∧ Optional o.value ∧ Optional o.css ∧
  Optional o.upload ∧ Optional o.blob

def Ready (o : Options) := Text o.name ∧ Optional o.value ∧ Optional o.css ∧
  Optional o.upload ∧ Text o.blob

def prepare (o : Options) (name value converted : Val) (upload : Option String)
    (blob : String) : Options :=
  ⟨fallback o.name name, fallback o.value (fallback converted value),o.css,
   match upload with
   | none => o.upload
   | some url => fallback o.upload (.str url),
   fallback o.blob (.str blob)⟩

theorem prepared {o name value converted upload blob}
    (h : Accept o) (hn : Text name) (hv : Optional value) (hc : Optional converted) :
    Ready (prepare o name value converted upload blob) := by
  obtain ⟨a,b,c,d,e⟩ := h
  refine ⟨choose a hn,maybe b (maybe hc hv),c,?_,choose e ⟨blob,rfl⟩⟩
  cases upload with
  | none => exact d
  | some u => exact .inr (choose d ⟨u,rfl⟩)

theorem normal {o name value converted upload blob result}
    {render : Options → Val → Prop}
    (h : Accept o) (hn : Text name) (hv : Optional value) (hc : Optional converted)
    (api : ∀ x v, Ready x → render x v → Text v)
    (run : render (prepare o name value converted upload blob) result) :
    Text result := api _ _ (prepared h hn hv hc) run

-- A nonempty data object is shared after the shallow outer copy.
-- Updating its selected keys must preserve the entire caller-side map.
abbrev DataMap := String → Option Val
def AllText (m : DataMap) := ∀ k v, m k = some v → Text v
def insert (m : DataMap) (k v : String) : DataMap :=
  fun j => if j = k then some ((m j).getD (.str v)) else m j

theorem aliasSafe {m k v} (h : AllText m) : AllText (insert m k v) := by
  intro j x eq
  unfold insert at eq
  split at eq
  · cases e : m j with
    | none => simp [e] at eq; exact ⟨v,eq.symm⟩
    | some y => simp [e] at eq; subst x; exact h j y e
  · exact h j x eq

example : ¬ Optional (fallback (.flag true) (.str "value")) := by
  simp [Optional, Text, fallback]
#print axioms normal
#print axioms aliasSafe
end EditorOptions
