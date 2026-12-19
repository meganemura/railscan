# frozen_string_literal: true
require "prism"
require "digest"
require "json"
require "rbs"

module JsonArrayExit
  module_function

  def local(n, name)
    Prism::LocalVariableReadNode === n && n.name == name && n.depth.zero?
  end

  def match(fn)
    p = fn.parameters
    return unless p && p.requireds.one? && Prism::RequiredParameterNode === p.requireds.first
    arg = p.requireds.first.name
    b = fn.body
    return unless Prism::BeginNode === b && !b.else_clause && !b.ensure_clause && b.statements&.body&.one?
    r = b.rescue_clause
    return unless r && !r.subsequent && Prism::NilNode === r.statements&.body&.last
    return if r.breadth_first_search { Prism::ReturnNode === _1 }
    guard = b.statements.body.first
    return unless Prism::IfNode === guard && !guard.subsequent && local(guard.predicate,arg) && guard.statements&.body&.size == 2
    assign, branch = guard.statements.body
    return unless Prism::LocalVariableWriteNode === assign && Prism::IfNode === branch
    call = assign.value
    return unless Prism::CallNode === call && call.receiver&.slice == "JSON" && call.name == :parse &&
      !call.block && !call.safe_navigation? && call.arguments&.arguments&.one? && local(call.arguments.arguments.first,arg)
    name = assign.name
    test = branch.predicate
    return unless Prism::CallNode === test && test.name == :is_a? && local(test.receiver,name) &&
      !test.block && !test.safe_navigation? && test.arguments&.arguments&.one? && test.arguments.arguments.first.slice == "Array"
    return unless branch.statements&.body&.one? && local(branch.statements.body.first,name)
    alt = branch.subsequent
    return unless Prism::ElseNode === alt && alt.statements&.body&.one?
    arr = alt.statements.body.first
    Prism::ArrayNode === arr && arr.elements.one? && local(arr.elements.first,name)
  end
end

if $PROGRAM_NAME == __FILE__
  root,prior,out = ARGV
  data = JSON.parse(File.read(prior))
  changed = 0
  data["evidence"].each do |e|
    next unless e["key"][1] == "singleton" && e["after"].end_with?(" -> (::Array[untyped] | nil)") && e.dig("origin","route","index")
    path = e.dig("origin","path")
    file = "#{root}/#{path}"
    raise unless Digest::SHA256.file(file).hexdigest == data["sources"][path]
    tree = Prism.parse_file(file)
    raise unless tree.success?
    defs = tree.value.statements.body.grep(Prism::ClassNode).select { _1.constant_path.slice == e["key"].first }
      .flat_map { _1.body.body.grep(Prism::SingletonClassNode) }.select { Prism::SelfNode === _1.expression }
      .flat_map { _1.body.body.grep(Prism::DefNode) }.select { !_1.receiver && _1.name.to_s == e["key"].last }
    next unless defs.one? && JsonArrayExit.match(defs.first)
    e["origin"]["json"] = {line:defs.first.location.start_line, assumes:"standard JSON.parse defaults, no custom conversions, String keys, standard Array and is_a?, no mutation before return"}
    e["after"].sub!("::Array[untyped]","::Array[::document_value]")
    changed += 1
  end
  Dir.mkdir(out)
  File.write("#{out}/evidence.json",JSON.pretty_generate(data))
  if changed.positive?
    File.write("#{out}/document_value.rbs","type document_value = ::String | ::Integer | ::Float | bool | nil | ::Array[::document_value] | ::Hash[::String, ::document_value]\n")
  end
  p changed
end
