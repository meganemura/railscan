import Lean.Data.Json
namespace Columns

structure Link where
  host : String
  name : String
  ahead : List String
  digest : String
  provider : String
  actual : String
  deriving Lean.FromJson

structure Row where
  owner : String
  name : String
  hosts : List String
  before : String
  after : String
  deriving Lean.FromJson

structure Bundle where
  links : List Link
  rows : List Row
  deriving Lean.FromJson

def one := "update_column"
def many := "update_columns"
def stub := "(*untyped, **untyped) ?{ (untyped) -> untyped } -> "
def result := stub ++ "bool"

def aligned (l : Link) :=
  l.ahead.isEmpty && l.actual == result &&
  ((l.name == one && l.digest == "43e01fd610d00627f9afe459e36558b6530091b1597bd55fc76236352927fb45") ||
   (l.name == many && l.digest == "5746b3ac1c57bcff581bdb61681b74bfc74e996690bde0d991cb8f4e586ad05a"))

def bound (ls : List Link) (h n : String) :=
  ls.any fun l => l.host == h && l.name == n && aligned l

def needs (ls : List Link) (h n : String) :=
  bound ls h many && (n == many || (n == one && bound ls h one))

def checked (ls : List Link) (r : Row) :=
  r.before == stub ++ "untyped" && r.after == result && !r.hosts.isEmpty &&
  r.hosts.all fun h => needs ls h r.name && ls.any fun l =>
    l.host == h && l.name == r.name && aligned l &&
      (r.owner.endsWith "::_Shared" || l.provider == r.owner)

theorem deps (ok : checked ls r = true) (mem : h ∈ r.hosts) :
    bound ls h many = true ∧ (r.name = many ∨ r.name = one ∧ bound ls h one = true) ∧
    r.after = result := by
  simp only [checked,Bool.and_eq_true,beq_iff_eq] at ok
  have w := List.all_eq_true.mp ok.2 h mem
  simp only [needs,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq] at w
  exact ⟨w.1.1,w.1.2,ok.1.1.2⟩

-- Abstract normal run indexed by receiver, actual arguments, pre/post
-- state, and value. Comparison represents the final affected_rows == 1.
abbrev Run (A S V : Type) := String → String → A → S → S → V → Prop

theorem normal {run : Run A S V} {compareOne : S → V → Prop}
    {boolean : V → Prop} (ok : checked ls r = true) (mem : h ∈ r.hosts)
    (forward : bound ls h one = true → ∀ a s t v, run h one a s t v →
      ∃ args mid, run h many args mid t v)
    (finish : bound ls h many = true → ∀ a s t v, run h many a s t v → compareOne t v)
    (ordinary : ∀ t v, compareOne t v → boolean v)
    (exit : run h r.name a s t v) : r.after = result ∧ boolean v := by
  obtain ⟨b,n,ty⟩ := deps ok mem
  refine ⟨ty,ordinary t v ?_⟩
  rcases n with eq | ⟨eq,link⟩
  · rw [eq] at exit
    exact finish b _ _ _ _ exit
  · rw [eq] at exit
    obtain ⟨args,mid,call⟩ := forward link a s t v exit
    exact finish b args mid t v call

#print axioms normal
end Columns
open Columns

def main (args : List String) : IO Unit := do
  let d ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Bundle))
  let keys := d.links.map fun l => (l.host,l.name)
  unless d.links.length == 40 && keys.eraseDups.length == 40 &&
      d.rows.length == 44 && d.rows.all (checked d.links) &&
      d.links.all (fun l => d.rows.any fun r => r.owner == l.provider &&
        r.name == l.name && r.hosts.contains l.host) do throw (IO.userError "coverage")
  let mut cuts := 0
  for l in d.links do
    let ls := d.links.filter fun x => x.host != l.host || x.name != l.name
    for r in d.rows do
      let expected := r.hosts.contains l.host && (l.name == many || r.name == one)
      if expected == checked ls r then throw (IO.userError "wrong cut")
      if expected then cuts := cuts + 1
  IO.println (d.links.length,d.rows.length,cuts)
