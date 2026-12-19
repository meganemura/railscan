# frozen_string_literal: true
require_relative "exit_ledger"
require_relative "short_exits"

module TimeGuard
  module_function

  def bare?(n)
    Prism::CallNode === n && !n.arguments && !n.block && !n.safe_navigation?
  end

  def derive(fn,path,data,indexes,constants)
    return unless !fn.parameters && !fn.receiver && Prism::StatementsNode === fn.body && fn.body.body.one?
    both = fn.body.body.first
    return unless Prism::AndNode === both && bare?(both.left)
    compare = both.right
    return unless Prism::CallNode === compare && [:>,:<].include?(compare.name) && !compare.block &&
      !compare.safe_navigation? && compare.arguments&.arguments&.one? && bare?(compare.receiver) && !compare.receiver.receiver
    duration = compare.arguments.arguments.first
    return unless bare?(duration) && duration.name == :ago &&
      (Prism::ConstantReadNode === duration.receiver || Prism::ConstantPathNode === duration.receiver)
    name = duration.receiver.slice.split("::").last
    matches = constants[name]
    return unless matches.one? && matches.first[:unit]
    read = ShortExits.witness(compare.receiver,path,indexes)
    return unless read && ["::ActiveSupport::TimeWithZone","(::ActiveSupport::TimeWithZone | nil)","(nil | ::ActiveSupport::TimeWithZone)"].include?(read[:call]["return_type"])
    guard = both.left
    if guard.name == :present? && bare?(guard.receiver) && !guard.receiver.receiver && guard.receiver.name == compare.receiver.name
      source = :present
    elsif !guard.receiver
      source = ShortExits.witness(guard,path,indexes)
      return unless source && source[:call]["return_type"] == "bool"
      return unless data["evidence"].one? { |e| e["key"] && source[:call]["method_decls"] == ["::#{e["key"].first}##{e["key"].last}"] && e["after"].end_with?(" -> bool") }
    else
      return
    end
    ["bool",{source:,read:,duration:matches.first, premise:"stable constant resolution and standard Rails duration and timestamp comparison, normal exits only; nil comparison raises and existing diagnostic stays"}]
  end
end

if $PROGRAM_NAME == __FILE__
  root = ARGV.first
  indexes = ARGV.drop(5).map { ShortExits.index(_1) }
  raise unless indexes.size == 2
  constants = Hash.new { |h,k| h[k] = [] }
  Dir["#{root}/app/models/**/*.rb"].sort.each do |src|
    tree = Prism.parse_file(src)
    raise unless tree.success?
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.grep(Prism::ConstantWriteNode).each do |n|
      value = n.value
      unit = value.name if TimeGuard.bare?(value) && Prism::IntegerNode === value.receiver &&
        [:second,:seconds,:minute,:minutes,:hour,:hours].include?(value.name)
      constants[n.name.to_s] << {unit:,path:src.delete_prefix("#{root}/"),sha:Digest::SHA256.file(src).hexdigest,line:n.location.start_line}
    end
  end
  ExitLedger.run(ARGV.take(5),"app/models/",scope:Prism::ModuleNode) do |fn,_,path,data|
    TimeGuard.derive(fn,path,data,indexes,constants)
  end
end
