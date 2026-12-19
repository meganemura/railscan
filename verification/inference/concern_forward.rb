# frozen_string_literal: true
require_relative "short_exits"
require_relative "exit_ledger"

module ConcernForward
  module_function

  def derive(fn, cls, path, data, facts, indexes)
    return unless !fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    node = fn.body.body.first
    return unless Prism::CallNode === node && !node.arguments && !node.block && !node.safe_navigation?
    recv = node.receiver
    return unless Prism::CallNode === recv && recv.name == :class && !recv.arguments && !recv.block &&
      !recv.safe_navigation? && Prism::SelfNode === recv.receiver
    owner = cls.constant_path.slice
    ext = owner+"::ClassMethods"
    dep = [ext,"instance",node.name.to_s]
    rows = data["evidence"].select { _1["key"] == dep }
    return unless rows.one?
    hit = ShortExits.witness(node,path,indexes)
    return unless hit && hit[:call]["method_decls"] == ["::#{ext}##{node.name}"]
    signature = RBS::Parser.parse_method_type(rows.first["after"])
    result = signature.type.return_type
    return unless RBS::Types::ClassInstance === result && result.name.absolute? && result.args.empty? &&
      hit[:call]["return_type"] == result.to_s
    spaces = facts["namespaces"]
    hosts = spaces.select { _1["includes"].include?(owner) }
    return unless hosts.any? && hosts.all? { _1["extends"].include?(ext) }
    names = hosts.map { _1["name"] }
    names.each do |parent|
      spaces.each do |child|
        names << child["name"] if child["superclass"] == parent && !names.include?(child["name"])
      end
    end
    return if spaces.any? { |s| names.include?(s["name"]) &&
      s["defined_methods"].any? { _1["singleton"] && _1["name"] == dep.last } }
    [result.to_s,{dep:,hit:,hosts:names, premise:"complete loaded host set, standard self.class and Concern dispatch, no shadowing by other extensions"}]
  end
end

if $PROGRAM_NAME == __FILE__
  args = ARGV.take(5)
  reports = ARGV.drop(5)
  raise unless reports.size == 2
  indexes = reports.map { ShortExits.index(_1) }
  ExitLedger.run(args,"app/models/",scope:Prism::ModuleNode) do |*params|
    ConcernForward.derive(*params,indexes)
  end
end
