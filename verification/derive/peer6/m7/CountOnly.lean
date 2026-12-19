import VoteWrites
open LobsterLoop VoteBatch VoteIdentity VoteRead VoteWrites
namespace CountOnly

-- The return class of the key reader is intentionally not required.
def needs := ["aggregate","each","readerDispatch","hash","increment","sort_by",
  "reverse_each","outerLast","innerLast","pairLength","effectCoverage"]
def ready (live : List String) := needs.all live.contains

def derive (live : List String) (ops : List Edit) :=
  if ready live then emit .unknown (ops.all (keeps .count)) .count else none

theorem independent (cache : Cache) :
    emit cache stable .count = emit .unknown stable .count := by
  cases stable <;> rfl

theorem revoke (req : key ∈ needs) (lost : key ∉ live) : derive live ops = none := by
  have off : ready live ≠ true := by
    intro h
    have yes := List.all_eq_true.mp h key req
    simp [lost] at yes
  simp [derive,off]

inductive Succ : V → V → Prop where
  | skip : Succ .nil .nil
  | integer : Succ .number .number
  | text : Succ .text .text

def nextType (live : List String) (ops : List Edit) :=
  if live.contains "succ" then derive live ops else none

theorem transitive (issued : nextType live ops = some spec)
    (steps : Collect hs xs) (sorted : List.Perm ys xs)
    (loop : Loop (votes (keyBound (summary hs))) (.array (ys.map pair)) v)
    (writes : Trace v ops w) (read : Read .count w out)
    (succ : Succ out final) : spec = "::Integer?" ∧ fits spec final := by
  unfold nextType derive at issued
  split at issued
  · split at issued
    · have emitOK := (independent (stable := ops.all (keeps .count)) (summary hs)).trans issued
      have prior := safeRead emitOK steps sorted loop writes read
      cases h : ops.all (keeps .count) <;> simp [emit,h,ty] at issued
      subst spec
      cases succ <;> simp [fits] at *
    · contradiction
  · contradiction
#print axioms transitive
#print axioms revoke
end CountOnly
open CountOnly
def main (args : List String) : IO Unit := do
  let all := "succ" :: needs
  unless nextType all [.key,.remove] == some "::Integer?" &&
    nextType all [.count] == none && nextType all [.unknown] == none &&
    derive needs [] == some "::Integer?" do throw (IO.userError "effects")
  for k in all do
    unless (nextType (all.erase k) []).isNone do throw (IO.userError k)
  let some t := nextType all [.key] | throw (IO.userError "no successor")
  IO.FS.writeFile args.head! s!"class ::HistogramConsumer\n  def last_count: () -> {t}\n  def next_count: () -> {t}\nend\n"
