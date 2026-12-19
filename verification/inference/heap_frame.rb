# frozen_string_literal: true
module HeapFrame
  module_function

  # A write-back restores a reference, not its type predicate.
  # Keep this premise distinct even if all local sends are classified.
  def obligation(evidence)
    {status: :required,at: :normal_exit,evidence:,
     predicate:"argument satisfies its entry type at readback, including reachable elements",
     requires:"no predicate-changing aliases, reentry, callbacks or concurrent mutation; receiver updates preserve the input predicate"}
  end
end
