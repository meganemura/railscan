import AssocBytes
open AssocChain AssocLower AssocBytes
def bodies : List (Nat × Raw) := [(935, (Raw.both (Raw.leaf "present") (Raw.send "Topic" (Raw.leaf "Story#topic") (Raw.leaf "idComparison")))),
  (936, (Raw.both (Raw.leaf "present") (Raw.send "Topic" (Raw.leaf "Story#topic") (Raw.leaf "idComparison")))),
  (937, (Raw.ternary (Raw.leaf "selfStory") (Raw.send "Topic" (Raw.leaf "Story#topic") (Raw.safeTap (Raw.leaf "Topic#super.headline"))))),
  (998, (Raw.optional "Category" (Raw.leaf "Tag#category") (Raw.leaf "Category#category"))),
  (1000, (Raw.assign (Raw.leaf "Category.find_by"))),
  (1023, (Raw.safeTap (Raw.leaf "Topic#super.headline"))),
  (1032, (Raw.send "Story" (Raw.safeTap (Raw.leaf "Topic#super.headline")) (Raw.leaf "interpolate"))),
  (1035, (Raw.savedLocal (Raw.leaf "Story#topic")))]
def declarations : List String := ["class ::Story",
  "  def headline?: () -> bool",
  "end",
  "class ::Story",
  "  def subhead?: () -> bool",
  "end",
  "class ::Story",
  "  def headline: () -> ::Story?",
  "end",
  "class ::Tag",
  "  def category_name: () -> ::String?",
  "end",
  "class ::Tag",
  "  def category_name=: (::String) -> ::Category?",
  "end",
  "class ::Topic",
  "  def headline: () -> ::Story?",
  "end",
  "class ::Topic",
  "  def merged_into_action: () -> ::String",
  "end",
  "class ::Topic",
  "  def take: (::Story, ::String) -> ::Topic?",
  "end",
  ""]
theorem replay : AssocBytes.all headers bodies declarations = true := by decide
theorem certificate {S : Type} {read : S → String → Value → S → Prop}
    (env : ∀ s k v t ty, baseline k = some ty → read s k v t → fits ty v) :
    Certified read headers bodies declarations := AssocBytes.file env replay
#print axioms replay
#print axioms certificate
