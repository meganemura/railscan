import CompositeCore
import FactoryInputs
open Body Composite FactoryInputs
namespace CompositeValues

def has (ty : String) (v : V) : Prop :=
  (ty = "::String" ∧ ∃ s, v = .str s) ∨ (ty = "::Symbol" ∧ ∃ s, v = .sym s)

inductive Encodes : Atom → Expr → Prop
  | str : Encodes ⟨"::String",""⟩ (.node "str" raw [])
  | sym : Encodes ⟨"::Symbol",""⟩ (.node "sym" raw [])
  | ref (h : key ≠ "") : Encodes ⟨ty,key⟩ (.node "constant" key [])

def Lookup (w : World) (r : Row) :=
  ∀ a ∈ r.keys ++ r.vals, a.source ≠ "" → a.source ∈ r.available →
    ∀ heap v post, w.send a.source w.self [] heap = some (.ok v,post) → has a.kind v

theorem element (lookup : Lookup w r) (member : a ∈ r.keys ++ r.vals)
    (live : Supported r.available a) (rel : Encodes a e)
    (ok : (eval w n e).run s = (.ok v,t)) : has a.kind v := by
  cases n with
  | zero => cases ok
  | succ n =>
    cases rel with
    | str => cases ok; exact .inl ⟨rfl,_,rfl⟩
    | sym => cases ok; exact .inr ⟨rfl,_,rfl⟩
    | @ref key ty nonempty =>
      change (finish (w.send key w.self [] s.heap)).run s = _ at ok
      generalize eq : w.send key w.self [] s.heap = answer at ok
      match answer with
      | none | some (.error _,_) => cases ok
      | some (.ok _,_) =>
        cases ok
        exact lookup _ member nonempty (live.resolve_left nonempty) _ _ _ eq

inductive Paired (p : Atom → α → Prop) : List Atom → List α → Prop
  | nil : Paired p [] []
  | cons {a x as xs} : p a x → Paired p as xs → Paired p (a::as) (x::xs)

theorem sequence (lookup : Lookup w r)
    (rel : Paired Encodes atoms es)
    (good : ∀ a ∈ atoms, a ∈ r.keys ++ r.vals ∧ Supported r.available a)
    (ok : (es.mapM (eval w n)).run s = (.ok vs,t)) :
    Paired (fun a v => has a.kind v) atoms vs := by
  induction rel generalizing s vs with
  | nil => cases ok; exact .nil
  | @cons a e atoms es enc _ ih =>
    rw [List.mapM_cons,bindStep] at ok
    cases step : (eval w n e).run s with
    | mk result u =>
      rw [step] at ok
      cases result with
      | error => cases ok
      | ok x =>
        dsimp only at ok
        rw [bindStep] at ok
        cases rest : (es.mapM (eval w n)).run u with
        | mk ys post =>
          rw [rest] at ok
          cases ys with
          | error => cases ok
          | ok xs =>
            cases ok
            obtain ⟨mem,live⟩ := good a (by simp)
            exact .cons (element lookup mem live enc step)
              (ih (fun z hz => good z (by simp [hz])) rest)

abbrev Matches := Paired (fun a v => has a.kind v)

theorem arrayItems (typed : Matches atoms vs)
    (tags : ∀ a ∈ atoms, a.kind = ty) : ∀ v ∈ vs, has ty v := by
  induction typed with
  | nil => simp
  | @cons a v as vs h _ ih =>
    intro x hx
    rcases List.mem_cons.mp hx with rfl | tail
    · rwa [← tags a (by simp)]
    · exact ih (fun b hb => tags b (by simp [hb])) x tail

def flatten (ks vs : List Atom) :=
  (ks.zip vs).flatMap fun (k,v) => [k,v]

inductive Pairs (ty : String) : List V → Prop
  | nil : Pairs ty []
  | cons : has "::Symbol" k → has ty v → Pairs ty xs → Pairs ty (k::v::xs)

theorem mapItems (len : ks.length = vs.length)
    (typed : Matches (flatten ks vs) xs)
    (keys : ∀ k ∈ ks, k.kind = "::Symbol") (vals : ∀ v ∈ vs, v.kind = ty) :
    Pairs ty xs := by
  induction ks generalizing vs xs with
  | nil => cases typed; exact .nil
  | cons k ks ih =>
    cases vs with
    | nil => cases len
    | cons v vs =>
      change Matches (k::v::flatten ks vs) xs at typed
      cases typed with
      | cons hk tail =>
        cases tail with
        | cons hv rest =>
          rw [keys k (by simp)] at hk
          rw [vals v (by simp)] at hv
          exact .cons hk hv (ih (Nat.succ.inj len) rest
            (fun a h => keys a (by simp [h])) (fun a h => vals a (by simp [h])))

def payload (r : Row) := if r.keys.isEmpty then r.vals else flatten r.keys r.vals

def Fits (ty : String) (xs : List V) :=
  (ty = "::Array[::String]" ∧ ∀ v ∈ xs, has "::String" v) ∨
  (ty = "::Hash[::Symbol, ::String]" ∧ Pairs "::String" xs) ∨
  (ty = "::Hash[::Symbol, ::Symbol]" ∧ Pairs "::Symbol" xs)

theorem result (cert : check r d = true) (lookup : Lookup w r)
    (rel : Paired Encodes (payload r) es)
    (ok : (es.mapM (eval w n)).run s = (.ok vs,t)) : Fits d.2 vs := by
  have schema := sound cert
  have good : ∀ a ∈ r.keys ++ r.vals, Supported r.available a := by
    intro a ha
    rcases schema with ⟨_,empty,all⟩ | ⟨_,keys,values⟩
    · exact (all a (by simpa [empty] using ha)).2
    · rcases List.mem_append.mp ha with key | value
      · exact (keys a key).2
      · rcases values with ⟨_,h⟩|⟨_,h⟩ <;> exact (h a value).2
  have subset : ∀ a ∈ payload r, a ∈ r.keys ++ r.vals := by
    intro a ha
    unfold payload at ha
    split at ha
    · exact List.mem_append.mpr (.inr ha)
    · obtain ⟨⟨k,v⟩,mem,h⟩ := List.mem_flatMap.mp ha
      simp at h
      rcases h with rfl | rfl
      · exact List.mem_append.mpr (.inl (List.of_mem_zip mem).1)
      · exact List.mem_append.mpr (.inr (List.of_mem_zip mem).2)
  have typed := sequence lookup rel (fun a h => ⟨subset a h,good a (subset a h)⟩) ok
  rcases schema with ⟨eq,empty,all⟩ | ⟨len,keys,values⟩
  · simp [payload,empty] at typed
    exact .inl ⟨eq,arrayItems typed fun a h => (all a h).1⟩
  · have nz := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp cert).1).2
    have ne : r.keys.isEmpty = false := by
      cases h : r.keys.isEmpty with
      | false => rfl
      | true =>
        have e := List.isEmpty_iff.mp h
        have hlen : r.vals.length = 0 := by rw [← len,e]; rfl
        simp [List.length_eq_zero_iff.mp hlen] at nz
    simp [payload,ne] at typed
    right
    rcases values with ⟨eq,h⟩|⟨eq,h⟩
    · exact .inl ⟨eq,mapItems len typed (fun a ha => (keys a ha).1) (fun a ha => (h a ha).1)⟩
    · exact .inr ⟨eq,mapItems len typed (fun a ha => (keys a ha).1) (fun a ha => (h a ha).1)⟩
#print axioms result

theorem noEscape {w : World} (rel : Paired Encodes atoms es) :
    ∀ s t v, (es.mapM (eval w n)).run s ≠ (.error (.ret v),t) := by
  induction rel with
  | nil => intro s t v e; cases e
  | @cons a x as xs enc _ ih =>
    intro s t v e
    rw [List.mapM_cons,bindStep] at e
    cases step : (eval w n x).run s with
    | mk result u =>
      rw [step] at e
      cases result with
      | error ex =>
        cases e
        cases n with
        | zero => cases step
        | succ n =>
          cases enc with
          | str | sym => cases step
          | @ref key ty _ =>
            change (finish (w.send key w.self [] s.heap)).run s = _ at step
            generalize w.send key w.self [] s.heap = answer at step
            match answer with
            | none | some (.error _,_) | some (.ok _,_) => cases step
      | ok y =>
        dsimp only at e
        rw [bindStep] at e
        cases more : (xs.mapM (eval w n)).run u with
        | mk vals z =>
          rw [more] at e
          cases vals with
          | ok => cases e
          | error => cases e; exact ih _ _ _ more

def collection (r : Row) (es : List Expr) :=
  if r.keys.isEmpty then Expr.node "array" "" es else Expr.node "hash" "" es

def pack (r : Row) (vs : List V) :=
  if r.keys.isEmpty then V.array vs else V.hash false vs

theorem normal (cert : check r d = true) (lookup : Lookup w r)
    (rel : Paired Encodes (payload r) es)
    (h : Allows w fuel (collection r es) s (.normal v) t) :
    ∃ vs, v = pack r vs ∧ Fits d.2 vs := by
  have eq := h.1
  cases fuel with
  | zero => cases eq
  | succ n =>
    have ev : eval w (n+1) (collection r es) =
        (es.mapM (eval w n) >>= fun vs => pure (pack r vs)) := by
      unfold collection pack
      cases r.keys.isEmpty <;> rfl
    unfold run at eq
    rw [ev,bindStep] at eq
    cases step : (es.mapM (eval w n)).run s with
    | mk res u =>
      rw [step] at eq
      cases res with
      | error e =>
        cases e with
        | ret y => exact False.elim (noEscape rel _ _ _ step)
        | _ => cases eq
      | ok vs =>
        cases eq
        exact ⟨vs,rfl,result cert lookup rel step⟩
#print axioms normal
end CompositeValues
