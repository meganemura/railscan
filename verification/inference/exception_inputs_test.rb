require_relative "exception_inputs"

def proof(arg, extra="")
  tree = Prism.parse(<<~SRC)
    class Fault < StandardError
      attr_reader :tag
      class << self
        def invalid
          new #{arg}
        end
      end
      def initialize(tag)
        @tag = tag.to_sym
      end
      #{extra}
    end
  SRC
  raise unless tree.success?
  ExceptionInputs.derive(tree.value.statements.body.first)
end

raise unless proof(":invalid")[:reader] == "tag"
raise if proof("unknown") || proof(":invalid", "def reset; @tag = nil; end")
foreign = Object.new
def foreign.to_sym = 7
fault = Class.new(StandardError) do
  attr_reader :tag
  def initialize(tag)
    @tag = tag.to_sym
  end
end
raise unless fault.new(foreign).tag == 7 && fault.allocate.tag.nil?
puts "exception inputs OK"
