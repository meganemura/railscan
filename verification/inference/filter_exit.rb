# frozen_string_literal: true
require "prism"

module FilterExit
  module_function

  def preserves?(fn)
    sig = fn.parameters
    return unless !fn.receiver && sig && sig.requireds.one? && Prism::RequiredParameterNode === sig.requireds.first &&
      Prism::RestParameterNode === sig.rest && sig.compact_child_nodes.size == 2
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    call = fn.body.body.first
    return unless Prism::CallNode === call && call.name == :reject && !call.arguments && !call.safe_navigation? &&
      Prism::LocalVariableReadNode === call.receiver && call.receiver.name == sig.requireds.first.name &&
      Prism::BlockNode === call.block
    nodes = [call.block]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.none? { Prism::BreakNode === _1 || Prism::ReturnNode === _1 || Prism::YieldNode === _1 }
  end

  def index(root, sources, facts)
    rules = {}
    sources.each do |path, sha|
      next unless path.start_with?("app/controllers/")
      src = "#{root}/#{path}"
      raise unless sha == Digest::SHA256.file(src).hexdigest && sha == facts["inputs"]["files"][path]
      tree = Prism.parse_file(src)
      raise unless tree.success?
      tree.value.statements.body.grep(Prism::ModuleNode).each do |mod|
        next unless Prism::StatementsNode === mod.body
        owner = mod.constant_path.slice
        defs = mod.body.body.grep(Prism::DefNode)
        defs.each do |fn|
          next unless preserves?(fn) && defs.one? { _1.name == fn.name }
          key = [owner, fn.name]
          rules[key] = rules.key?(key) ? nil : {owner:, path:, sha:, name:fn.name, line:fn.location.start_line}
        end
      end
    end
    rules.compact
  end

  def resolve(owner, spaces, filters, name)
    chain = []
    until !owner || chain.include?(owner)
      matches = spaces.select { _1["name"] == owner }
      return unless matches.one?
      space = matches.first
      chain << owner
      return if space["defined_methods"].any? { !_1["singleton"] && _1["name"] == name.to_s }
      found = space["includes"].filter_map { filters[[_1, name]] }
      return if found.size > 1
      if found.one?
        rule = found.first
        return unless spaces.one? { |m| m["name"] == rule[:owner] &&
          m["defined_methods"].one? { !_1["singleton"] && _1["name"] == name.to_s } }
        return rule.merge(chain:, premise:"unique effective dispatch to included filter, standard Parameters#reject with block")
      end
      owner = space["superclass"]
    end
  end
end
