import Body
open Body
namespace HashExit
abbrev Heap := String → V
def write (h : Heap) (k : String) (x : V) : Heap := fun j => if j = k then x else h j

theorem preserve (h : Heap) (k : String) (x : V) (P : V → Prop)
    (old : ∀ j, P (h j)) : (∀ j, P (write h k x j)) ↔ P x := by
  constructor
  · intro ok
    simpa [write] using ok k
  · intro ok j
    unfold write
    split
    · exact ok
    · exact old j

def intOnly : V → Prop | .num _ => True | _ => False

theorem missed (h : Heap) :
    ¬ intOnly (write h "v" (.str "s") "v") := by
  simp [write,intOnly]

theorem terminal (effect : V → Option Heap) (x : V) (h : Heap)
    (normal : effect x = some h) :
    (effect x).map (fun _ => V.num 1) = some (.num 1) := by
  rw [normal]
  rfl
#print axioms preserve
#print axioms missed
#print axioms terminal
end HashExit
