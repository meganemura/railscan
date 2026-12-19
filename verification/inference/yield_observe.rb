# frozen_string_literal: true
# Read both products of the actual checker before choosing a projection.
require "test_helper"
module YieldObserve
  def body_type(node,typing,parents)
    if node&.type == :block && node.children.first.children[1] == :visit
      send,_,body = node.children
      call = typing.call_of(node:node)
      puts JSON.generate(outer:type_of(node,typing),line:node.location.line,
        inner:type_of(body,typing),decls:call.method_decls.map { _1.method_name.to_s })
    end
    super
  end
end
module YieldReport
  def results(paths=[])
    list = super
    files_with_results.keys.each do |path|
      rows = files_with_results.fetch(path).fetch("calls",[])
      next if rows.empty?
      puts JSON.generate(rows.select { %w[visit name].include?(_1["method_name"]) })
    end
    list
  end
end
Sigfactory::Project.prepend(YieldObserve)
Sigfactory::ScarpProject.prepend(YieldReport)
