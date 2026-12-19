# frozen_string_literal: true
require "prism"
require "rbs"
require "digest"

module OptionIngress
  module_function

  def derive(source,target,facts,contracts,sites)
    ast = Prism.parse(source)
    return unless ast.success? && facts[:closed] && facts[:private] && facts[:boot] &&
      facts[:source] == Digest::SHA256.hexdigest(source) && ast.value.statements.body.one?
    host = ast.value.statements.body.first
    return unless Prism::ClassNode === host && Prism::StatementsNode === host.body
    owner = host.constant_path.slice
    defs = host.body.body.grep(Prism::DefNode).select { Prism::SelfNode === _1.receiver }
    selected = defs.select { _1.name == target }
    return unless selected.one? && selected.first.parameters&.compact_child_nodes&.one? &&
      Prism::RequiredParameterNode === selected.first.parameters.requireds.first
    nodes = [host]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    calls = nodes.grep(Prism::CallNode)
    return if calls.any? { %i[send __send__ public_send method define_method alias_method].include?(_1.name) }
    entries = calls.select { _1.name == target }
    return if entries.empty? || entries.map { _1.location.start_offset }.sort != facts[:entries]
    proof = entries.map do |call|
      return if call.receiver || call.block || !call.arguments&.arguments&.one?
      fn = defs.select { _1.body.is_a?(Prism::StatementsNode) && _1.body.body == [call] }
      return unless fn.one? && !fn.first.parameters
      arg = call.arguments.arguments.first
      return unless Prism::CallNode === arg && !arg.arguments && !arg.block
      site = sites.fetch(call.location.start_offset)
      return unless site[:target] == "::#{owner}.#{target}" && site[:boot] == facts[:boot] &&
        site[:argument] == arg.location.start_offset && site[:complete]
      contract = contracts.fetch(site.fetch(:read))
      return unless contract[:boot] == facts[:boot] && contract[:id] && contract[:standard] &&
        contract[:selector] == arg.name && contract[:owner] == site[:owner]
      signature = RBS::Parser.parse_method_type(contract.fetch(:signature))
      return unless signature.to_s.match?(/\A\(\) -> bool\??\z/)
      nullable = arg.safe_navigation? || signature.type.return_type.to_s == "bool?"
      {site:,contract:,nullable:,caller:fn.first.name,call:call.location.start_offset}
    end
    {type:proof.any? { _1[:nullable] } ? "bool?" : "bool",proof:,facts:,status: :conditional,
      premise:"complete private callers, normal returns, exact generated reader dispatch and stable API contracts"}
  rescue KeyError, RBS::BaseError
    nil
  end
end

module OptionIngress
  module_function
  def connect(source,boot,model,generated,calls,target,closed:)
    return unless boot && model[:private] && model[:type] == "ActiveModel::Type::Boolean"
    owner = model.fetch(:owner)
    rows = calls.select { _1[:name].to_sym == target }
    return unless rows.any?
    tree = Prism.parse(source).value
    nodes = [tree]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    decls = {}
    sites = {}
    rows.each do |row|
      line = row.fetch(:line)
      matches = nodes.grep(Prism::CallNode).select { _1.name == target && _1.location.start_line == line }
      return unless matches.one? && row[:kind] == "typed" && row[:reached].one?
      call = matches.first
      return unless call.arguments&.arguments&.one?
      arg = call.arguments.arguments.first
      return unless Prism::CallNode === arg
      readers = calls.select { _1[:name].to_sym == arg.name && _1[:line] == line }
      return unless readers.one? && readers.first[:kind] == "typed" && readers.first[:reached] == ["::#{owner}##{arg.name}"]
      return unless model[:methods].include?([arg.name.to_s,"#{owner}::GeneratedAttributeMethods"])
      decl = generated.lines.grep(/ def #{Regexp.escape(arg.name.to_s)}: /)
      return unless decl.one?
      read = readers.first[:reached].first
      decls[read] = {id:Digest::SHA256.hexdigest(generated),owner:,selector:arg.name,standard:true,
        boot:,signature:decl.first.split(": ",2).last.strip}
      sites[call.location.start_offset] = {read:,owner:,target:row[:reached].first,argument:arg.location.start_offset,
        boot:,complete:true,call:row,reader:readers.first}
    end
    facts = {boot:,source:Digest::SHA256.hexdigest(source),closed:,private:model[:private],entries:sites.keys.sort}
    derive(source,target,facts,decls,sites)
  end
end
