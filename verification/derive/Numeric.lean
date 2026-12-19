namespace NumericFlow
inductive Kind where
| int | float
deriving DecidableEq

inductive Val where
| int (n : Int)
| float (n : Float)

def kind : Val → Kind
| .int _ => .int
| .float _ => .float

inductive Op where
| add | sub | div

inductive E where
| input (i : Fin 4)
| one | smoothing
| binary (op : Op) (x y : E)
| log (x : E)
| sqrt (x : E)

def join : Kind → Kind → Kind
| .int, .int => .int
| _, _ => .float

def infer : E → Kind
| .input _ | .one => .int
| .smoothing | .log _ | .sqrt _ => .float
| .binary _ x y => join (infer x) (infer y)

-- Normal results only. The caller supplies dispatch and numeric API laws.
structure API where
  bin : Op → Val → Val → Val → Prop
  math : Bool → Val → Val → Prop
  arithmetic : ∀ o x y z, bin o x y z → kind z = join (kind x) (kind y)
  transcendental : ∀ b x z, math b x z → kind z = .float

inductive Run (a : API) (ρ : Fin 4 → Val) : E → Val → Prop
| arg i : Run a ρ (.input i) (ρ i)
| one : Run a ρ .one (.int 1)
| smooth : Run a ρ .smoothing (.float 0.5)
| binary {o x y u v z} : Run a ρ x u → Run a ρ y v → a.bin o u v z → Run a ρ (.binary o x y) z
| log {x u z} : Run a ρ x u → a.math false u z → Run a ρ (.log x) z
| sqrt {x u z} : Run a ρ x u → a.math true u z → Run a ρ (.sqrt x) z

theorem sound {a ρ e v} (inputs : ∀ i, kind (ρ i) = .int)
    (h : Run a ρ e v) : kind v = infer e := by
  induction h with
  | arg i => exact inputs i
  | one | smooth => rfl
  | binary _ _ h l r => rw [a.arithmetic _ _ _ _ h, l, r]; rfl
  | log _ h | sqrt _ h => exact a.transcendental _ _ _ h

open E

-- Ordered SQL rows, duplicate keys use the last value (Array#to_h).
inductive Cell where
| text (s : String)
| count (n : Int)
| null
deriving DecidableEq

def RowsOK (rows : List (Cell × Cell)) : Prop :=
  ∀ p ∈ rows, (∃ s, p.1 = .text s) ∧ (∃ n, p.2 = .count n)

def lookup (k : Cell) (rows : List (Cell × Cell)) : Option Cell :=
  match rows with
  | [] => none
  | (x,y)::xs => (lookup k xs).orElse fun _ => if k = x then some y else none

theorem hash {rows k v} (ok : RowsOK rows) (hit : lookup k rows = some v) :
    (∃ s, k = .text s) ∧ (∃ n, v = .count n) := by
  induction rows with
  | nil => simp [lookup] at hit
  | cons p ps ih =>
    obtain ⟨x,y⟩ := p
    cases h : lookup k ps with
    | some z =>
      simp [lookup,h] at hit
      subst z
      exact ih (fun p hp => ok p (by simp [hp])) h
    | none =>
      by_cases he : k = x
      · subst k
        simp [lookup,h] at hit
        subst v
        exact ok (x,y) (by simp)
      · simp [lookup,h,he] at hit

def render : Kind → String
| .int => "::Integer"
| .float => "::Float"

def signature (l r : Kind) : String :=
  "class ::HotspotTerm\n  def self.all_doc_frequencies: (::Array[::String]) -> (::Hash[::String, ::Integer])\nend\n" ++
  "class ::HotspotTerm\n  def self.log_odds: (::Integer, ::Integer, ::Integer, ::Integer) -> ([ " ++
  render l ++ ", " ++ render r ++ " ])\nend\n"
