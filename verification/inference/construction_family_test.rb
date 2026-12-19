require_relative "construction_family"
src = <<~APP
  class Box
    def initialize(value)
      @saved = value
    end
    def self.make = Box.new(1)
    def self.empty = allocate
  end
APP
proof = {evidence:[{write:src.index("@saved"),allocation:src.index("new(")}]}
check = ->(s) { ConstructionFamily.inspect_source(s,:@saved,proof) }
raise unless check.call(src)
["def reset; @saved = 1; end", "def reset; @saved ||= 2; end", "def reset; send(:initialize, 0); end",
 "def reset; instance_variable_set(:@saved, 0); end", "def self.extra = Box.new(nil)",
 "def call; method(:initialize).call(1); end","attr_writer :saved"].each do |body|
  raise body if check.call(src.sub(/end\s*\z/,body+"\nend"))
end
