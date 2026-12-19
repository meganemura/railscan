# frozen_string_literal: true
require_relative "lexical"

module Caller
  module Override
    refine Array do
      def replace(xs); self; end
    end
  end
  using Override
  def self.build(src)
    Module.new.tap { |m| m.module_eval(src) }
  end
end

src = <<~RB
  class Ticket; end
  module Inner
    refine Array do
      #{""}
    end
  end
  class Relay
    using Inner
    def run(other); a=[Ticket.new]; a << other; 1.times { a.replace([Ticket.new]); a.each { |x| consume(x) } }; end
    def consume(x) = x
  end
RB
raise if Lexical.decode(src)
raise unless Lexical.decode(src,isolated:true).first == ".standard"
[Module.new.tap { |m| m.module_eval(src) }, Caller.build(src)].each_with_index do |m,i|
  [nil,false,:other].each do |other|
    a = []
    r = m::Relay.new
    r.define_singleton_method(:consume) { |x| a << (m::Ticket === x ? :ticket : x) }
    r.run(other)
    p a
    raise unless a == (i.zero? ? [:ticket] : [:ticket,other])
  end
end
