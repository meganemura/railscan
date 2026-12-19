# frozen_string_literal: true
# Read both products of the actual checker before choosing a projection.
require "test_helper"
module MapObserve
  def body_type(node,typing,parents)
    if node.type == :block && node.children.first.children[1] == :map
      send,_,body = node.children
      call = typing.call_of(node:node)
      puts JSON.generate(outer:type_of(node,typing),receiver:type_of(send.children.first,typing),
        inner:type_of(body,typing),decls:call.method_decls.map { _1.method_name.to_s })
    end
    super
  end
end
module MapReport
  def results(paths=[])
    list = super
    paths.each do |path|
      rows = files_with_results.fetch(path).fetch("calls")
      puts JSON.generate(rows.select { %w[map payload].include?(_1["method_name"]) })
    end
    list
  end
end
Sigfactory::Project.prepend(MapObserve)
Sigfactory::ScarpProject.prepend(MapReport)
