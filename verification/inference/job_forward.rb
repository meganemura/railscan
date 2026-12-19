# frozen_string_literal: true
require_relative "private_forwarding"

module JobForward
  module_function
  # All incoming paths must end at the same perform input; a cycle
  # with no incoming seed cannot supply a type.
  def solve(owner,local,space,positions,seed,entry:nil)
    return [{},[]] unless seed && space && space["prepends"] == []
    private_names = local.filter_map do |r|
      name = r[:key].last
      next unless r[:types]&.first == "untyped" && r[:params].one?
      param = r[:node].parameters.requireds.first
      next unless Prism::RequiredParameterNode === param
      defs = space.fetch("defined_methods").select { !_1["singleton"] && _1["name"] == name.to_s }
      name if defs.one? && defs.first.values_at("visibility","parameters") == ["private",[["req",param.name.to_s]]]
    end
    edges = local.flat_map do |r|
      PrivateForwarding.index(r[:node].slice,private_names).map do |e|
        loc = e.location
        origin = r[:node].location
        start = [loc.start_line+origin.start_line-1,loc.start_character_column+(loc.start_line == 1 ? origin.start_character_column : 0)]
        finish = [loc.end_line+origin.start_line-1,loc.end_character_column+(loc.end_line == 1 ? origin.start_character_column : 0)]
        edge = e.to_h.except(:location).merge(path:r[:path],line:start.first,sha:r[:sha],start:,finish:)
        if ENV["JOB_RECEIVER"] == "split" && e.foreign
          matches = positions.select do |(path,a,b,name),*|
            path == r[:path] && name == e.callee.to_s && a.values_at("line","column") == start && b.values_at("line","column") == finish
          end
          if matches.one?
            _,kind,decls,_ = matches.first
            if kind == "typed" && Array(decls).one? && decls.first.start_with?("::") &&
               decls.first.end_with?("##{e.callee}") && decls.first != "#{owner}##{e.callee}"
              edge[:separate_dispatch] = matches.first
            end
          end
        end
        edge
      end
    end
    root = :perform
    if entry
      root = :__array_element__
      return [{},edges] if local.any? { _1[:key].last == root }
      entries = Array === entry ? entry : [entry]
      entries.each do |point|
        sites = edges.select { _1.slice(:path,:start,:finish,:callee,:caller) == point }
        next unless sites.one? && sites.first[:reason] == :origin
        sites.first.merge!(caller:root,reason:nil,entry:point)
      end
    end
    graph = {}
    private_names.each do |name|
      sites = edges.select { _1[:callee] == name && !_1[:separate_dispatch] }
      hits = positions.select { |_,_,ds,_| Array(ds).include?("#{owner}##{name}") }
      next if sites.empty? || sites.any? { _1[:reason] }
      next unless hits.all? { |_,k,ds,_| k == "typed" && ds == ["#{owner}##{name}"] }
      if entry
        next unless hits.map { |(path,start,*),*| [path,start.values_at("line","column")] }.tally == sites.map { _1.values_at(:path,:start) }.tally
      else
        next unless hits.map { |(path,start,*),*| [path,start["line"]] }.tally == sites.map { _1.values_at(:path,:line) }.tally
      end
      graph[name] = sites.map { _1[:caller] }.uniq
    end
    loop do
      prior = graph.keys
      reached = [root]
      reached.each { |n| graph.each { |k,v| reached << k if v.include?(n) && !reached.include?(k) } }
      graph.delete_if { |k,v| !reached.include?(k) || !(v-prior-[root]).empty? }
      break if prior == graph.keys
    end
    [graph.keys.to_h { [_1,seed] },edges]
  end
end
