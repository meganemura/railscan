# frozen_string_literal: true
require "fileutils"
require "tsort"
require File.expand_path("verification/derive/inventory")
require_relative "context_terms"
require_relative "guarded_case"

# Project the arguments to finite syntax origins. Unobserved or computed
# arguments are open. A branch can ignore an open argument, never use it
# as a known literal. Follow both arms even when a test appears constant.
class ContextGraph
  include TSort
  include GuardedCase
  attr_reader :nodes
  def initialize(rows,reports,app,registration,attrs)
    @nodes = {}
    @app = app
    @targets = rows.select { _1[:key][1] == :instance }.group_by { "#{_1[:key][0]}##{_1[:key][2]}" }
    @indices = reports.map { |rep| rep["calls"].group_by(&:first) }
    @reports = reports
    @records = JSON.parse(File.read(registration))["ledger"]
    @attrs = JSON.parse(File.read(attrs))
    @models = JSON.parse(File.read("#{app}/.sigfactory/facts.json")).fetch("models").to_h { [_1["name"],_1] }
  end
  def tsort_each_node(&block) = nodes.each_key(&block)
  def tsort_each_child(key,&block) = nodes.fetch(key)[:deps].each(&block)
  def literal_origin(expr,params,args)
    term = input(expr,params,args)
    case term
    when Prism::NilNode, Prism::IntegerNode, Prism::SymbolNode, Prism::StringNode, Prism::TrueNode, Prism::FalseNode
      term
    when Prism::HashNode
      term if term.elements.all? { |pair| Prism::AssocNode === pair && [Prism::StringNode,Prism::SymbolNode].include?(pair.key.class) && literal(pair.value) }
    end
  end
  def token(term) = term&.slice
  def visit(row,args)
    id = JSON.generate([row[:key],args.map { token(_1) }])
    return id if nodes.key?(id)
    info = row.slice(:key,:site,:sha,:path,:body).merge(deps:[],sites:[],seeds:[],open:false)
    nodes[id] = info
    body = row[:node].body
    valid = @reports.all? { _1.dig("sources",row[:path]) == row[:sha] }
    if !valid || !row[:decl] || !body.is_a?(Prism::StatementsNode) || !body.body.one? ||
        (row[:node].parameters&.requireds || []).size != row[:params].size
      info[:open] = true
      return id
    end
    walk(body.body.first,row,args,info)
    id
  end
  def walk(expr,row,args,info)
    return if ENV["GUARDED_CASE"] == "1" && guarded_case(expr,row,args,info)
    if Prism::IfNode === expr && Prism::ElseNode === expr.subsequent &&
        !expr.predicate.breadth_first_search { |n| Prism::LocalVariableWriteNode === n || Prism::ReturnNode === n || Prism::BlockNode === n }
      [expr.statements,expr.subsequent.statements].each do |arm|
        if Prism::StatementsNode === arm && arm.body.one?
          walk(arm.body.first,row,args,info)
        else
          info[:open] = true
        end
      end
      return
    end
    unless Prism::CallNode === expr && !expr.safe_navigation? && !expr.block
      info[:open] = true
      return
    end
    params = row[:params]
    proof = {}
    value = if expr.name == :pluck
              projection(expr,params,args,@models,@attrs,proof,@app)
            else
              update_result(expr,params,args,@records,proof,@app)
            end
    if value
      info[:seeds] << {value:,proof:}
      return
    end
    loc = expr.location
    key = [row[:path],{"line"=>loc.start_line,"column"=>loc.start_character_column},
           {"line"=>loc.end_line,"column"=>loc.end_character_column},expr.name.to_s]
    dispatch = @indices.map do |idx|
      entries = idx[key]
      entries.first.last if entries&.one? && entries.first[1] == "typed"
    end.uniq
    targets = @targets[dispatch.first.first] if dispatch.size == 1 && dispatch.first&.size == 1 && dispatch.first.first
    actuals = expr.arguments&.arguments || []
    unless targets&.one? && actuals.size == targets.first[:params].size &&
        actuals.none? { Prism::SplatNode === _1 || Prism::KeywordHashNode === _1 || Prism::ForwardingArgumentsNode === _1 }
      info[:open] = true
      return
    end
    info[:sites] << key
    info[:deps] << visit(targets.first,actuals.map { literal_origin(_1,params,args) })
  end
  def solve
    results = {}
    strongly_connected_components.each do |component|
      rows = component.map { nodes.fetch(_1) }
      incoming = (rows.flat_map { _1[:deps] }.uniq-component).map { results.fetch(_1) }
      types = rows.flat_map { _1[:seeds].map { |s| s[:value] } }
      reason = if rows.any? { _1[:open] } || incoming.any?(&:nil?) then "open"
               elsif types.empty? && incoming.empty? then "no productive exit"
               end
      answer = (types + incoming.compact.flatten).uniq.sort unless reason
      component.each do |id|
        nodes[id].merge!(component:,reason:,answer:)
        results[id] = answer
      end
    end
    results
  end
end

return unless $PROGRAM_NAME == __FILE__

app,source,registration,attrs,out = ARGV
raise if File.exist?(out)
reports = %w[scarp steep].map { JSON.parse(File.read("#{source}/#{_1}.json")).last }
raise unless reports.all? { _1["entries"].empty? }
rows = Inventory.measure(app,"#{source}/sig")
graph = ContextGraph.new(rows,reports,app,registration,attrs)
roots = rows.filter_map do |r|
  next unless r[:key][1] == :instance && r[:decl]&.end_with?("-> untyped")
  [r,graph.visit(r,Array.new(r[:params].size))]
end
answers = graph.solve
FileUtils.cp_r(source,out)
changes = roots.filter_map do |r,id|
  types = answers[id]
  # Direct projection signatures require their own overload collision gate.
  next if graph.nodes.fetch(id)[:deps].empty?
  next unless types
  result = types.one? ? types.first : "(#{types.join(' | ')})"
  if ENV["GUARDED_ROW_VIEW"] == "1"
    result = guarded_row_view(graph.nodes,id,types) || result
  end
  path = "#{out}/sig/#{r[:file]}"
  text = File.read(path)
  raise unless text.scan(r[:decl]).one? && text.sub!(r[:decl],r[:decl].delete_suffix("untyped")+result)
  RBS::Parser.parse_signature(text)
  File.write(path,text)
  {id:,result:}
end
p changes
p [Inventory.summary(rows),Inventory.summary(Inventory.measure(app,"#{out}/sig"))]
File.write("#{out}/graph.json",JSON.pretty_generate({verified:false,nodes:graph.nodes,changes:,
  requires:"stable exact dispatch, normal completion only, ordinary literal data and relation behavior, no parameter mutations or hidden exits",
  revoke:"rebuild from roots whenever source, registration, target, actual argument or contract changes"}))
