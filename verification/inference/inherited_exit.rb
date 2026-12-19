# frozen_string_literal: true

module InheritedExit
  module_function

  def union(fn, defs, owner, spaces, evidence)
    return unless !fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    write = fn.body.body.first
    return unless Prism::InstanceVariableWriteNode === write
    read = write.value
    return unless Prism::CallNode === read && !read.receiver && !read.arguments && !read.block
    candidates = defs.select { _1.name == read.name }
    return unless candidates.one?
    stub = candidates.first
    return unless !stub.receiver && !stub.parameters && Prism::StatementsNode === stub.body && stub.body.body.one?
    stop = stub.body.body.first
    return unless Prism::CallNode === stop && stop.name == :raise && !stop.receiver && !stop.block &&
      stop.arguments&.arguments&.one?
    err = stop.arguments.arguments.first
    return unless Prism::CallNode === err && err.name == :new && !err.block && !err.safe_navigation? &&
      Prism::ConstantReadNode === err.receiver && err.receiver.name == :NotImplementedError &&
      err.arguments&.arguments&.all? { Prism::StringNode === _1 }
    children = spaces.select { _1["superclass"] == owner }.map { _1["name"] }.sort
    return if children.empty? || spaces.any? { children.include?(_1["superclass"]) }
    dependencies = children.map do |child|
      key = [child, "instance", read.name.to_s]
      row = evidence.find { _1[:key] == key }
      return unless row && row.dig(:origin,:fields,:via)
      {key:, result:row[:after].split(" -> ").last}
    end
    ["(" + dependencies.map { _1[:result] }.uniq.join(" | ") + ")",
      {dependencies:, write:write.name, raise_line:stop.location.start_line,
       premise:"complete boot subclass set, Kernel.raise has no normal exit, exact virtual dispatch, assignment value only; no global ivar conclusion"}]
  end
end
