# frozen_string_literal: true

require_relative "overlay"
require "tmpdir"
Dir.mktmpdir do |dir|
  root, candidates, dest = %w[base proposals output].map { File.join(dir,_1) }
  Dir.mkdir(root)
  Dir.mkdir(candidates)
  text = <<~RBS
    # 非ASCII位置
    class ::Order
      def id: () -> ::Integer
      def self.count: () ?{ (?) -> untyped } -> untyped
      def accepts?: (::String label) ?{ () -> bool } -> untyped
      def rejects?: (?::String label) -> untyped
      def fetch: (*untyped) -> untyped
    end
  RBS
  File.write("#{root}/order.rbs",text)
  File.write("#{candidates}/conditional.rbs", <<~RBS)
    class ::Order
      def id: () -> ::Integer?
      def self.count: () -> ::Integer
      def fetch: (::Integer) -> ::Order
    end
  RBS
  partial = %w[accepts? rejects?].map { {key:["Order",_1],arity:1,type:"bool?",verified:false} }
  File.write("#{candidates}/branches.json",JSON.generate(partial))
  RailsFacts::Overlay.run(root,candidates,dest)
  expected = text.sub("} -> untyped","} -> ::Integer")
  expected = expected.sub("bool } -> untyped","bool } -> bool?")
  raise unless File.read("#{dest}/conditional/order.rbs") == expected
  raise unless File.read("#{root}/order.rbs") == text
end
