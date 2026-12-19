namespace RenderPaths

inductive Route where
  | component | template

inductive Normal (component partialResult : V → Prop) : Route → V → Prop where
  | renderIn : component v → Normal component partialResult .component v
  | renderPartial : partialResult v → Normal component partialResult .template v

theorem sufficient {ok : V → Prop}
    (call : Normal comp renderer route v)
    (inBody : route = .component → ∀ x, comp x → ok x)
    (inPartial : route = .template → ∀ x, renderer x → ok x) : ok v := by
  cases call with
  | renderIn h => exact inBody rfl _ h
  | renderPartial h => exact inPartial rfl _ h

#print axioms sufficient
end RenderPaths
