# frozen_string_literal: true
require "json"
require_relative "normal_tail_graph"

# May-dependencies, not claims that a controller input is the sole blocker.
# Preserve control dependencies, alternate writes, and unresolved receivers.
module FrameworkFrontier
  module_function
  def nodes(root)
    list = [root].compact
    list.each { list.concat(_1.compact_child_nodes) }
  end

  def graph(rows)
    edges = Hash.new { |h,k| h[k] = [] }
    roots = {}
    slots = {}
    rows.each do |key,row|
      owner,kind,_ = key
      fn = row[:fn]
      next unless fn.body
      body = nodes(fn.body)
      body.each do |n|
        ref = [key,n.location.start_offset,n.location.end_offset,n.type]
        children = n.compact_child_nodes.map { |c| [key,c.location.start_offset,c.location.end_offset,c.type] }
        edges[ref].concat(children)
        case n
        when Prism::LocalVariableReadNode
          edges[ref] << [key,:local,n.name]
        when Prism::LocalVariableWriteNode,Prism::LocalVariableOrWriteNode,Prism::LocalVariableAndWriteNode
          edges[[key,:local,n.name]] << ref
        when Prism::InstanceVariableReadNode
          edges[ref] << [owner,kind,:ivar,n.name]
        when Prism::InstanceVariableWriteNode,Prism::InstanceVariableOrWriteNode,Prism::InstanceVariableAndWriteNode
          edges[[owner,kind,:ivar,n.name]] << ref
        when Prism::CallNode
          if %i[params request session].include?(n.name) && !n.arguments &&
              (!n.receiver || Prism::SelfNode === n.receiver) && row[:path].include?("/app/controllers/")
            roots[ref] = [row[:path],n.location.start_line,n.name,n.location.start_offset]
          end
          target = if !n.receiver || Prism::SelfNode === n.receiver
            [owner,kind,n.name]
          elsif Prism::ConstantReadNode === n.receiver
            [n.receiver.name.to_s,:singleton,n.name]
          end
          next unless rows[target]
          edges[ref] << [target,:return]
          formals = rows[target][:fn].parameters&.requireds.to_a
          args = n.arguments&.arguments.to_a
          next if args.any? { |a| Prism::SplatNode === a }
          formals.zip(args).each do |formal,arg|
            next unless Prism::RequiredParameterNode === formal && arg
            edges[[target,:local,formal.name]] << [key,arg.location.start_offset,arg.location.end_offset,arg.type]
          end
        end
      end
      endings = body.grep(Prism::ReturnNode)
      endings << (Prism::StatementsNode === fn.body ? fn.body.body.last : fn.body)
      edges[[key,:return]].concat(endings.compact.map { [key,_1.location.start_offset,_1.location.end_offset,_1.type] })
      slots[[key,:return]] = [row[:path],fn.location.start_line]
      fn.parameters&.requireds.to_a.grep(Prism::RequiredParameterNode).each do |param|
        slots[[key,:local,param.name]] = [row[:path],fn.location.start_line]
      end
    end
    [edges,roots,slots]
  end

  def solve(rows,derived)
    edges,roots,slots = graph(rows)
    inverse = Hash.new { |h,k| h[k] = [] }
    edges.each { |to,from| from.uniq.each { inverse[_1] << to } }
    hits = Hash.new { |h,k| h[k] = [] }
    roots.each do |root,site|
      queue = [root]
      seen = {root=>0}
      queue.each do |n|
        hits[n] << [seen[n],site] if slots.key?(n)
        inverse[n].each do |target|
          next if seen.key?(target)
          seen[target] = seen[n]+1
          queue << target
        end
      end
    end
    hits.map do |slot,sources|
      key,kind,name = slot
      file,line = slots.fetch(slot)
      state = kind == :return && derived.include?(key) ? "conditional_return" : "research_gap"
      [state,sources.size,sources.map(&:first).min,*key,name || :return,file,line,
        sources.map { _1.last[2] }.uniq.sort.join(","),sources.sort.map { _1.last.join(":") }.join(";")]
    end.sort_by { |state,n,d,*tail| [state == "research_gap" ? 0 : 1,-n,d,tail.join(":")] }
  end
end
if $PROGRAM_NAME == __FILE__
  root,ledger,out = ARGV
  files = Dir[root+"/app/**/*.rb"].sort.to_h { [_1,File.read(_1)] }
  rows = NormalTailGraph.index(files)
  records = File.readlines(ledger).grep(/^\[\[".*\.rb",/).map { JSON.parse(_1) }
  raise records.size.inspect unless records.size == 769
  derived = records.filter_map { |_,k,t| [k[0],k[1].to_sym,k[2].to_sym] if t }
  result = FrameworkFrontier.solve(rows,derived)
  p result.map(&:first).tally
  p result.select { _1.first=="research_gap" }.map { _1[6]==:return ? :return : :param }.tally
  header = %w[research_state origins shortest owner kind method slot path line input sites]
  File.write(out,([header]+result.take(50)).map { _1.join("\t")+"\n" }.join)
end
