# frozen_string_literal: true

require "prism"

# Isolated units only. Neither digest equality nor a clean parse
# certifies the bootstrap, evaluation context or absence of hooks.
module Lexical
  module_function

  def decode(source, isolated: false)
    return unless isolated
    parsed = Prism.parse(source)
    return unless parsed.success?
    top = parsed.value.statements.body
    return unless top.size == 3
    ticket,inner,relay = top
    return unless ticket.slice == "class Ticket; end" && Prism::ModuleNode === inner &&
      Prism::ClassNode === relay && inner.body && relay.body
    refinement = inner.body.body.first
    return unless Prism::CallNode === refinement && refinement.name == :refine &&
      Prism::BlockNode === refinement.block
    methods = refinement.block.body&.body || []
    return unless methods.all? { Prism::DefNode === _1 }
    effect = case methods.map(&:slice)
             when [] then ".standard"
             when ["def replace(xs); self; end"] then ".ignoreReset"
             when ["def each; yield :other; self; end"] then ".yieldForeign"
             end
    return unless effect
    run = relay.body.body[1]
    return unless Prism::DefNode === run && run.body
    first = run.body.body[1]
    return unless Prism::CallNode === first && first.name == :<<
    value = first.arguments&.arguments&.first&.slice
    return unless ["other","Ticket.new"].include?(value)
    exact = <<~RB
      class Ticket; end
      module Inner
        refine Array do
          #{methods.first&.slice}
        end
      end
      class Relay
        using Inner
        def run(other); a=[Ticket.new]; a << #{value}; 1.times { a.replace([Ticket.new]); a.each { |x| consume(x) } }; end
        def consume(x) = x
      end
    RB
    return unless source == exact
    [effect,value == "other" ? "[.token,.external]" : "[.token,.token]"]
  end
end
