namespace ViewRequest

inductive Value where
  | bool (value : Bool)
  | absent
  | text (s : String)
  | policy (id : Nat)

-- Request fields and Boolean configuration are boundary contracts.
structure Request where
  policy : Option Nat
  nonce : Option String
  enabled : Bool
  sessionEnabled : Bool
  headerOnly : Bool
  token : String

inductive Method where
  | policy | nonce | protect | embed | token
  deriving DecidableEq

def execute (r : Request) : Method → Value
  | .policy => (r.policy.map Value.policy).getD .absent
  | .nonce => (r.nonce.map Value.text).getD .absent
  | .protect => .bool (r.enabled && r.sessionEnabled)
  | .embed => .bool (r.enabled && r.sessionEnabled && !r.headerOnly)
  | .token => .text r.token

def render : Method → String
  | .policy => "::ActionDispatch::ContentSecurityPolicy?"
  | .nonce => "::String?"
  | .protect | .embed => "bool"
  | .token => "::String"

def accepts : String → Value → Bool
  | "::ActionDispatch::ContentSecurityPolicy?", .policy _
  | "::ActionDispatch::ContentSecurityPolicy?", .absent
  | "::String?", .absent | "::String?", .text _
  | "::String", .text _ | "bool", .bool _ => true
  | _, _ => false

theorem sound (r : Request) (m : Method) : accepts (render m) (execute r m) = true := by
  cases m with
  | policy => unfold execute; cases r.policy <;> rfl
  | nonce => unfold execute; cases r.nonce <;> rfl
  | _ => rfl

example : accepts "bool" (.policy 1) = false := rfl
#print axioms sound
end ViewRequest
open ViewRequest

def main : IO Unit := do
  for method in [Method.policy,.nonce,.protect,.embed,.token] do
    IO.println (render method)
