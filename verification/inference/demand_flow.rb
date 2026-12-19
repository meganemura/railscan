# frozen_string_literal: true
require_relative "tuple_query"

class DemandGraph < ContextGraph
  # nil is a normal value, never evidence of an Array receiver.
  def allow_implicit_nil? = false
  def initialize(width,index,strict,*args)
    @width,@index,@strict = width,index,strict
    super(*args)
  end

  def projection(expr,params,args,models,attrs,proof,app)
    return unless expr.arguments&.arguments&.size == @width
    return if @strict && !super
    super(expr,params,args,models,attrs,proof,app,only:@index)
  end

  # A Data reader provides no evidence of tuple shape.
  def update_result(*) = nil
end

app,source,data,attrs,out,mode = ARGV
raise unless %w[strict demand].include?(mode) && !File.exist?(out)
reports = %w[scarp steep].map { JSON.parse(File.read("#{source}/#{_1}.json")).last }
raise unless reports.all? { _1["entries"].empty? }
rows = Inventory.measure(app,"#{source}/sig")
targets = rows.select { _1[:key][1] == :instance }.group_by { "#{_1[:key][0]}##{_1[:key][2]}" }
FileUtils.cp_r(source,out)
graphs = {}
queries = rows.filter_map do |r|
  next unless r[:decl]&.end_with?("-> untyped") && reports.all? { _1["sources"][r[:path]] == r[:sha] }
  names,index,dispatch = tuple_query(r,reports)
  next unless names && ["::Array#map","unresolved"].include?(dispatch.first)
  definitions = targets[dispatch.last]
  next unless definitions&.one?
  target = definitions.first
  key = [names.size,index]
  graph = graphs[key] ||= DemandGraph.new(*key,mode == "strict",rows,reports,app,data,attrs)
  id = graph.visit(target,Array.new(target[:params].size))
  [r,{key:,id:,dispatch:,binding:names.fetch(index)}]
end
answers = graphs.transform_values(&:solve)
changes = queries.filter_map do |r,q|
  values = answers.fetch(q[:key]).fetch(q[:id])
  next unless values
  result = "::Array[#{values.join(" | ")}]"
  path = "#{out}/sig/#{r[:file]}"
  text = File.read(path)
  raise unless text.scan(r[:decl]).one? && text.sub!(r[:decl],r[:decl].delete_suffix("untyped")+result)
  RBS::Parser.parse_signature(text)
  File.write(path,text)
  r.slice(:key,:site,:sha,:path).merge(query:q,result:)
end
summary = [rows,Inventory.measure(app,"#{out}/sig")].map { Inventory.summary(_1) }
p [changes.map { _1[:key].last },summary]
File.write("#{out}/demand.json",JSON.pretty_generate({verified:false,mode:,summary:,changes:,
  graphs:graphs.map { |key,g| {key:,nodes:g.nodes} },queries:queries.map(&:last),
  inputs:[attrs,data,"#{app}/.sigfactory/facts.json"].map { Digest::SHA256.file(_1).hexdigest },
  assumes:"fixed dispatch, all normal exits standard multi-column pluck with stable width, ordinary Array#map destructuring, no mutation",
  revoke:"rebuild on changes to input, source, checker targets, tuple shape, schema or contracts"}))
