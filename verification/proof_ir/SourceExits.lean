-- A small source language for independent checking of proposed Ruby exits.
namespace Sigfactory.SourceExits

abbrev Bytes := List Nat

def ascii (s : List Char) : Bytes := s.map Char.toNat

inductive Origin where
  | receiver | argument | field (key : Bytes) | yes | no | noneValue
  deriving DecidableEq

inductive Value where
  | nilValue | boolean (b : Bool) | object (id : Nat)

structure Frame where
  receiver : Value
  argument : Value
  -- The caller supplies nil for an unset variable.
  read : Bytes → Value

def get (f : Frame) : Origin → Value
  | .receiver => f.receiver
  | .argument => f.argument
  | .field key => f.read key
  | .yes => .boolean true
  | .no => .boolean false
  | .noneValue => .nilValue

def truth : Value → Bool
  | .nilValue => false
  | .boolean b => b
  | .object _ => true

-- A short circuit returns the operand itself, including nil and objects.
inductive Expr where
  | atom (a : Origin)
  | branch (test positive negative : Origin)
  | short (stop : Bool) (left right : Origin)

inductive Runs (f : Frame) : Expr → Value → Prop where
  | atom : Runs f (.atom a) (get f a)
  | yes : truth (get f t) = true → Runs f (.branch t a b) (get f a)
  | no : truth (get f t) = false → Runs f (.branch t a b) (get f b)
  | skip : truth (get f a) = s → Runs f (.short s a b) (get f a)
  | next : truth (get f a) ≠ s → Runs f (.short s a b) (get f b)

def exits : Expr → List Origin
  | .atom a => [a]
  | .branch _ a b | .short _ a b => [a, b]

-- Syntactic alternatives can be unreachable. This is an upper bound.
theorem covered {f e v} (h : Runs f e v) :
    ∃ a ∈ exits e, v = get f a := by
  cases h with
  | atom | yes _ | skip _ => exact ⟨_, .head _, rfl⟩
  | no _ | next _ => exact ⟨_, .tail _ (.head _), rfl⟩

theorem total (f : Frame) (e : Expr) : ∃ v, Runs f e v := by
  cases e with
  | atom => exact ⟨_, .atom⟩
  | branch t a b =>
    cases h : truth (get f t) with
    | false => exact ⟨_, .no h⟩
    | true => exact ⟨_, .yes h⟩
  | short s a b =>
    by_cases h : truth (get f a) = s
    · exact ⟨_, .skip h⟩
    · exact ⟨_, .next h⟩

def initial (field : Bool) (x : Nat) : Bool :=
  x == 95 || (97 <= x && x <= 122) || (field && 65 <= x && x <= 90)

def ident (xs : Bytes) (field : Bool := false) : Bool :=
  initial field (xs.head?.getD 0) &&
    xs.tail.all (fun x => initial field x || (48 <= x && x <= 57))

def readAtom (param : Option Bytes) (xs : Bytes) : Option Origin := do
  if xs == ascii ['s', 'e', 'l', 'f'] then return .receiver
  if xs == ascii ['t', 'r', 'u', 'e'] then return .yes
  if xs == ascii ['f', 'a', 'l', 's', 'e'] then return .no
  if xs == ascii ['n', 'i', 'l'] then return .noneValue
  if decide (param = some xs) then return .argument
  guard (xs.head? == some 64 && ident xs.tail true)
  return .field xs

def readExpr (param : Option Bytes) (line : Bytes) : Option Expr := do
  let read := readAtom param
  let tokens := List.splitOn 32 line
  let token := fun i => ((tokens.drop i).head?).getD []
  if tokens.length == 1 then return .atom (← read (token 0))
  if tokens.length == 3 then
    let op := token 1
    guard (op == ascii ['&', '&'] || op == ascii ['|', '|'])
    return .short (op == ascii ['|', '|']) (← read (token 0)) (← read (token 2))
  guard (tokens.length == 5 && token 1 == [63] && token 3 == [58])
  return .branch (← read (token 0)) (← read (token 2)) (← read (token 4))

-- A one-line nullary definition. Only one atom is allowed. Separate
-- tokens before removing spaces so a second statement cannot disappear.
def compact (name source : Bytes) : Option Expr := do
  let head := ascii ['d', 'e', 'f', ' '] ++ name
  let parts := List.splitOn 59 source
  let first := parts.head?.getD []
  let last := ascii ['e', 'n', 'd']
  if parts.length == 3 then
    guard (first == head && ((parts.drop 2).head?.getD []).dropWhile (· == 32) == last)
    return .atom (← readAtom none ((parts.drop 1).head?.getD [] |>.dropWhile (· == 32)))
  let tail ← if parts.length == 2 then do
      guard (first == head)
      pure ((parts.drop 1).head?.getD [])
    else do
      let start := head ++ ascii ['(', ')', ' ']
      guard (parts.length == 1 && source.take start.length == start)
      pure (source.drop start.length)
  let pair := List.splitOn 32 (tail.dropWhile (· == 32))
  guard (pair.length == 2 && pair.getLast? == some last)
  return .atom (← readAtom none (pair.head?.getD []))

-- Only applied to header and atom lines in a language with no quoting.
-- Reject all unexpected tokens before the first comment.
def beforeComment (line : Bytes) : Bytes :=
  let code := line.takeWhile (· != 35)
  (code.reverse.dropWhile (· == 32)).reverse

def headerParam (name header : Bytes) (arg : Bool) : Option (Option Bytes) := do
  let head := ascii ['d', 'e', 'f', ' '] ++ name
  guard (header.take head.length == head)
  let rest := header.drop head.length
  if !arg then
    guard rest.isEmpty
    return none
  let param ← if rest.head? == some 40 then do
      guard (rest.getLast? == some 41)
      pure rest.tail.dropLast
    else do
      guard (rest.head? == some 32)
      pure rest.tail
  guard (ident param)
  return some param

-- The whole definition, without its surrounding class or trailing newline.
-- Never discard a prefix statement, default argument, rescue or ensure.
def decode (name : Bytes) (arg : Bool) (source : Bytes) : Option Expr := do
  guard (ident name || ((name.getLast? == some 63 || name.getLast? == some 33) && ident name.dropLast))
  let lines := List.splitOn 10 source
  if lines.length == 1 then
    guard (!arg)
    return ← compact name source
  let header ← lines.head?
  let param ← headerParam name (beforeComment header) arg
  let body := lines.tail.dropWhile (fun line => (line.dropWhile (· == 32)).head? == some 35)
  guard (body.length == 2)
  let expr ← body.head?
  let last ← body.getLast?
  guard (last.dropWhile (· == 32) == ascii ['e', 'n', 'd'])
  readExpr param ((beforeComment expr).dropWhile (· == 32))

def check (name : Bytes) (arg : Bool) (source : Bytes) (claim : List Origin) : Bool :=
  match decode name arg source with
  | none => false
  | some e => decide (exits e = claim)

def Executes (name : Bytes) (arg : Bool) (source : Bytes) (f : Frame) (v : Value) : Prop :=
  ∃ e, decode name arg source = some e ∧ Runs f e v

theorem sound {name arg source claim} (h : check name arg source claim = true)
    (f : Frame) :
    (∃ v, Executes name arg source f v) ∧
    ∀ v, Executes name arg source f v → ∃ a ∈ claim, v = get f a := by
  unfold check at h
  cases hd : decode name arg source with
  | none => rw [hd] at h; contradiction
  | some e =>
    rw [hd] at h
    have eq : exits e = claim := of_decide_eq_true h
    subst claim
    obtain ⟨v, hv⟩ := total f e
    refine ⟨⟨v, e, hd, hv⟩, ?_⟩
    rintro w ⟨other, ho, run⟩
    rw [hd] at ho
    cases ho
    exact covered run

-- A single origin (including a reader or projection) yields exact identity.
theorem exactOrigin {name arg source claim a}
    (h : check name arg source claim = true)
    (same : ∀ o ∈ claim, o = a) (f : Frame) (v : Value) :
    Executes name arg source f v ↔ v = get f a := by
  obtain ⟨⟨w, hw⟩, all⟩ := sound h f
  have unique : ∀ x, Executes name arg source f x → x = get f a := by
    intro x hx
    obtain ⟨o, ho, eq⟩ := all x hx
    exact eq.trans (congrArg (get f) (same o ho))
  exact ⟨unique v, fun hv => (hv.trans (unique w hw).symm).symm ▸ hw⟩

theorem singleton {name arg source a}
    (h : check name arg source [a] = true) (f : Frame) (v : Value) :
    Executes name arg source f v ↔ v = get f a := by
  apply exactOrigin h
  intro o ho
  cases ho with
  | head => rfl
  | tail _ impossible => cases impossible

-- A normalized forward-only instruction stream. Jump distances count
-- instructions after the branch, not encoded bytes or label numbers.
inductive Op where
  | push (origin : Origin)
  | dup | pop | leave
  | jumpIf (condition : Bool) (distance : Nat)
  deriving DecidableEq

def execute (f : Frame) : Nat → List Op → List Value → Option Value
  | 0, _, _ => none
  | _ + 1, [], _ => none
  | n + 1, op :: tail, stack =>
    match op with
    | .push a => execute f n tail (get f a :: stack)
    | .leave => if stack.length == 1 then stack.head? else none
    | .dup => stack.head?.bind (fun v => execute f n tail (v :: stack))
    | .pop => if stack.isEmpty then none else execute f n tail stack.tail
    | .jumpIf b d =>
      match stack with
      | [] => none
      | v :: rest => execute f n (if truth v == b then tail.drop d else tail) rest

def compile : Expr → List Op
  | .atom a => [.push a, .leave]
  | .branch t a b => [.push t, .jumpIf false 2, .push a, .leave, .push b, .leave]
  | .short s a b => [.push a, .dup, .jumpIf s 2, .pop, .push b, .leave]

theorem simulation {f e v} (h : Runs f e v) :
    execute f 6 (compile e) [] = some v := by
  cases h with
  | atom => rfl
  | yes h => simp only [compile, execute, h]; rfl
  | no h => simp only [compile, execute, h]; rfl
  | @skip a s b h =>
    simp only [compile, execute, List.head?, Option.bind, h]
    cases s <;> rfl
  | @next a s b h =>
    simp only [compile, execute, List.head?, Option.bind]
    cases ht : truth (get f a) <;> cases s <;> first | rfl | exact absurd ht h

def matchesCode (name : Bytes) (arg : Bool) (source : Bytes) (code : List Op) : Bool :=
  match decode name arg source with
  | none => false
  | some e => decide (compile e = code)

theorem agreement {name arg source code}
    (ok : matchesCode name arg source code = true) (f : Frame) (v : Value) :
    Executes name arg source f v ↔ execute f 6 code [] = some v := by
  unfold matchesCode at ok
  cases hd : decode name arg source with
  | none => rw [hd] at ok; contradiction
  | some e =>
    rw [hd] at ok
    have eq : compile e = code := of_decide_eq_true ok
    subst code
    constructor
    · rintro ⟨other, ho, run⟩
      rw [hd] at ho
      cases ho
      exact simulation run
    · intro result
      obtain ⟨w, hw⟩ := total f e
      have same := (simulation hw).symm.trans result
      cases same
      exact ⟨e, hd, hw⟩

-- A second execution model retains the actual label names and branch
-- opcodes. No distances or basic blocks are supplied by the producer.
inductive Word where
  | push (origin : Origin)
  | dup | pop | leave
  | branchif (target : Bytes)
  | branchunless (target : Bytes)
  | mark (label : Bytes)
  deriving DecidableEq

def seek (target : Bytes) : List Word → List Word
  | [] => []
  | w :: ws =>
    match w with
    | .mark label => if target = label then ws else seek target ws
    | .push _ | .dup | .pop | .leave | .branchif _ | .branchunless _ => seek target ws

def runWords (f : Frame) : Nat → List Word → List Value → Option Value
  | 0, _, _ => none
  | _ + 1, [], _ => none
  | n + 1, w :: ws, stack =>
    match w with
    | .push a => runWords f n ws (get f a :: stack)
    | .leave => if stack.length == 1 then stack.head? else none
    | .dup => stack.head?.bind (fun v => runWords f n ws (v :: stack))
    | .pop => if stack.isEmpty then none else runWords f n ws stack.tail
    | .mark _ => runWords f n ws stack
    | .branchif label =>
      stack.head?.bind (fun v => runWords f n (if truth v then seek label ws else ws) stack.tail)
    | .branchunless label =>
      stack.head?.bind (fun v => runWords f n (if truth v then ws else seek label ws) stack.tail)

def assemble (label : Bytes) : Expr → List Word
  | .atom a => [.push a, .leave]
  | .branch t a b =>
    [.push t, .branchunless label, .push a, .leave, .mark label, .push b, .leave]
  | .short s a b =>
    [.push a, .dup, (match s with | true => .branchif label | false => .branchunless label),
      .pop, .push b, .mark label, .leave]

theorem atLabel (label : Bytes) (ws : List Word) :
    seek label (.mark label :: ws) = ws := by
  rw [seek]
  exact ite_eq_left rfl

theorem seekElse (label : Bytes) (a : Origin) (ws : List Word) :
    seek label (.push a :: .leave :: .mark label :: ws) = ws := atLabel label ws

theorem seekReturn (label : Bytes) (b : Origin) (ws : List Word) :
    seek label (.pop :: .push b :: .mark label :: ws) = ws := atLabel label ws

theorem labelSimulation {f e v} (h : Runs f e v) (label : Bytes) :
    runWords f 7 (assemble label e) [] = some v := by
  cases h with
  | atom => rfl
  | @yes t a b h =>
    let tail : List Word := [.push a, .leave, .mark label, .push b, .leave]
    change runWords f 5 (if truth (get f t) then tail else seek label tail) [] = _
    rw [h]; rfl
  | @no t a b h =>
    let tail : List Word := [.push a, .leave, .mark label, .push b, .leave]
    change runWords f 5 (if truth (get f t) then tail else seek label tail) [] = _
    rw [h, show seek label tail = [.push b, .leave] from seekElse label a _]; rfl
  | @skip a s b h =>
    let tail : List Word := [.pop, .push b, .mark label, .leave]
    have jump : seek label tail = [.leave] := seekReturn label b _
    cases s with
    | false =>
      change runWords f 4 (if truth (get f a) then tail else seek label tail) [get f a] = _
      rw [h, jump]; rfl
    | true =>
      change runWords f 4 (if truth (get f a) then seek label tail else tail) [get f a] = _
      rw [h, jump]; rfl
  | @next a s b h =>
    let tail : List Word := [.pop, .push b, .mark label, .leave]
    cases s with
    | false =>
      change runWords f 4 (if truth (get f a) then tail else seek label tail) [get f a] = _
      cases ht : truth (get f a) <;> first | rfl | exact absurd ht h
    | true =>
      change runWords f 4 (if truth (get f a) then seek label tail else tail) [get f a] = _
      cases ht : truth (get f a) <;> first | rfl | exact absurd ht h

def matchesWords (name : Bytes) (arg : Bool) (source label : Bytes) (words : List Word) : Bool :=
  match decode name arg source with
  | none => false
  | some e => decide (assemble label e = words)

theorem labelAgreement {name arg source label words}
    (ok : matchesWords name arg source label words = true) (f : Frame) (v : Value) :
    Executes name arg source f v ↔ runWords f 7 words [] = some v := by
  unfold matchesWords at ok
  cases hd : decode name arg source with
  | none => rw [hd] at ok; contradiction
  | some e =>
    rw [hd] at ok
    have eq : assemble label e = words := of_decide_eq_true ok
    subst words
    constructor
    · rintro ⟨other, ho, run⟩
      rw [hd] at ho
      cases ho
      exact labelSimulation run label
    · intro result
      obtain ⟨w, hw⟩ := total f e
      have same := (labelSimulation hw label).symm.trans result
      cases same
      exact ⟨e, hd, hw⟩


theorem argumentBound {param : Option Bytes} {word : Bytes}
    (h : readAtom param word = some .argument) : param = some word := by
  unfold readAtom at h
  split at h
  · contradiction
  split at h
  · contradiction
  split at h
  · contradiction
  split at h
  · contradiction
  split at h
  · rename_i eq
    exact of_decide_eq_true eq
  · cases ok : (word.head? == some 64 && ident word.tail true) <;> rw [ok] at h <;> cases h

-- Re-read both the header and operand for a claimed direct projection.
-- A bare identifier in a nullary method may be an implicit send.
def operand (source : Bytes) : Bytes :=
  let lines := List.splitOn 10 source
  let body := lines.tail.dropWhile (fun line => (line.dropWhile (· == 32)).head? == some 35)
  (beforeComment (body.head?.getD [])).dropWhile (· == 32)

def bindingCheck (name source localName : Bytes) : Bool :=
  let header := beforeComment ((List.splitOn 10 source).head?.getD [])
  decide (headerParam name header true = some (some localName) ∧
    readAtom (some localName) (operand source) = some .argument)

theorem sameBinding {name source localName}
    (ok : bindingCheck name source localName = true) :
    headerParam name (beforeComment ((List.splitOn 10 source).head?.getD [])) true =
      some (some localName) ∧ operand source = localName := by
  unfold bindingCheck at ok
  dsimp only at ok
  obtain ⟨header, read⟩ := of_decide_eq_true ok
  exact ⟨header, (Option.some.inj (argumentBound read)).symm⟩

end Sigfactory.SourceExits
