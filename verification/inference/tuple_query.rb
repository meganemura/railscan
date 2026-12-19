# frozen_string_literal: true
require_relative "context_graph"

# Scarp spans the message; Steep spans the attached block too.
# Both spans come from this exact Prism node. Refuse duplicate hits.
def map_hits(report,path,call)
  loc = call.location
  endpoints = [call.message_loc,loc].map { |l| {"line"=>l.end_line,"column"=>l.end_character_column} }
  start = {"line"=>loc.start_line,"column"=>loc.start_character_column}
  report.fetch("calls").select do |(file,from,to,name),*|
    file == path && from == start && endpoints.include?(to) && name == "map"
  end
end

def tuple_query(r,reports)
  expr = single(r)
  return if expr&.safe_navigation?
  return unless expr&.name == :map && !expr.arguments && Prism::CallNode === expr.receiver
  return if expr.receiver.safe_navigation?
  block = expr.block
  return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters
  params = block.parameters.parameters
  return unless params && params.requireds.size >= 2 && params.requireds == params.compact_child_nodes
  return unless params.requireds.all? { Prism::RequiredParameterNode === _1 }
  names = params.requireds.map(&:name)
  return unless names.uniq == names && block.parameters.locals.empty?
  return unless Prism::StatementsNode === block.body && block.body.body.one?
  read = block.body.body.first
  return unless Prism::LocalVariableReadNode === read && read.depth.zero? && (index = names.index(read.name))
  dispatch = [expr,expr.receiver].map do |call|
    loc = call.location
    finish = call.equal?(expr) ? call.message_loc : loc
    key = [r[:path],{"line"=>loc.start_line,"column"=>loc.start_character_column},
           {"line"=>finish.end_line,"column"=>finish.end_character_column},call.name.to_s]
    targets = reports.map do |rep|
      hits = call.equal?(expr) ? map_hits(rep,r[:path],call) : rep["calls"].select { _1.first == key }
      next unless hits.one?
      hits.first[1] == "typed" ? hits.first.last : (["unresolved"] if hits.first[1] == "untyped")
    end.uniq
    targets.first.first if targets.size == 1 && targets.first&.size == 1 && targets.first.first
  end
  [names,index,dispatch]
end
