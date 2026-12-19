# Trusted generated fixtures only. No files supplied by an application run.
require_relative "flow"

module Cases
  def self.chain(entry, step = "carry(item, false)")
    <<~SRC
      class Chain
        def start(other) = (#{entry})
        private
        def visit(item) = #{step}
        def carry(payload, again)
          visit(payload) if again
          payload
        end
      end
    SRC
  end

  CASES = {
    narrow: chain('carry("tea", false); visit(1)'),
    union: chain('carry("tea", true); visit(1)'),
    correlated: chain('if other; carry(1, other); else; carry("tea", other); end'),
    reversed: chain('if other; carry("tea", other); else; carry(1, other); end'),
    unseen: chain('carry("tea", other); visit(1)'),
    cycle: chain('carry(1, true); visit("tea")', 'carry(item, true)'),
    mixed_cycle: chain('carry(1, other); visit("tea")', 'carry(item, true)'),
    external: chain('carry(other, true)'),
    seedless: chain('other')
  }.freeze
end
