# frozen_string_literal: true
require "fileutils"
require_relative "relation_states"
require File.expand_path("verification/derive/inventory")

# Summarize a unary method as an operation on the caller's relation.
# A summary never assigns one global type to an open relation parameter.
class RelationSummaries < RelationStates
  def call_of(row)
    node = row[:node]
    return unless Prism::StatementsNode === node.body && node.body.body.one?
    expr = node.body.body.first
    return unless Prism::CallNode === expr && !expr.block && !expr.safe_navigation?
    expr
  end

  def target(row,call)
    @path = row[:path]
    return unless Prism::ConstantReadNode === call.receiver || Prism::ConstantPathNode === call.receiver
    kind,decl, = @calls[key(call)]
    return unless kind == "typed" && decl&.one?
    return unless decl.first == "::#{call.receiver.slice.delete_prefix('::')}.#{call.name}"
    decl.first
  end

  def summarize(rows)
    available = {}
    loop do
      added = {}
      rows.each do |row|
        owner,kind,name = row[:key]
        next unless kind == :singleton && row[:params].one? && row[:member]
        id = "#{owner}.#{name}"
        next if available.key?(id)
        formal = row[:node].parameters.requireds.first
        next unless Prism::RequiredParameterNode === formal
        call = call_of(row)
        next unless call
        local = ->(n) { Prism::LocalVariableReadNode === n && n.name == formal.name && n.depth.zero? }
        args = call.arguments&.arguments || []
        step = [id,row[:path],row[:sha],row[:site],call.slice]
        if local.call(call.receiver) && ((call.name == :count && args.empty?) ||
            ([:sum,:maximum,:minimum].include?(call.name) && args.one? && Prism::SymbolNode === args.first))
          added[id] = [call,[step]]
        elsif args.one? && local.call(args.first) && (dependency = available[target(row,call)])
          added[id] = [dependency.first,[step]+dependency.last]
        end
      end
      break if added.empty?
      available.merge!(added)
    end
    available
  end

  def solve(rows,dest)
    summaries = summarize(rows)
    changes = Hash.new { |h,k| h[k] = [] }
    evidence = rows.filter_map do |row|
      next unless row[:types]&.last == "untyped"
      call = call_of(row)
      next unless call && call.arguments&.arguments&.one?
      summary = summaries[target(row,call)]
      next unless summary
      @nodes = @files.fetch(@path)
      trace = []
      model,group = relation(call.arguments.arguments.first,trace)
      state,type = aggregate(summary.first,model,group,trace)
      if type
        loc = row[:member].overloads.first.method_type.type.return_type.location
        changes[row[:file]] << [loc.start_pos,loc.end_pos,type]
      end
      {site:key(call),sha:row[:sha],method:row[:key],before:row[:decl],chain:summary.last,state:,type:,trace:}
    end
    changes.each do |file,edits|
      text = File.read("#{dest}/#{file}")
      edits.sort.reverse_each do |a,b,type|
        raise unless text[a...b] == "untyped"
        text[a...b] = type
      end
      RBS::Parser.parse_signature(text)
      File.write("#{dest}/#{file}",text)
    end
    evidence
  end
end

if $PROGRAM_NAME == __FILE__
  app,input,attrs,base,out = ARGV
  Dir.mkdir(out)
  dest = "#{out}/sig"
  FileUtils.cp_r(base,dest)
  FileUtils.cp("#{base}/../contexts.json",out)
  report = JSON.parse(File.read(input)).first
  engine = RelationSummaries.new(app,report,attrs)
  before = Inventory.measure(app,base)
  proof = engine.solve(before,dest)
  after = Inventory.measure(app,dest)
  p [Inventory.summary(before),Inventory.summary(after)]
  p proof.map { _1.values_at(:method,:state,:type) }
  File.write("#{out}/proof.json",JSON.pretty_generate({proof:,verified:false,
    requires:["stable singleton targets and unchanged forwarded formal", "normal completion, fresh standard relation and no injected scopes",
      "valid enum storage, ordinary SQL and registered adapter", "no fact exported for the shared helper or open external receiver"]}))
end
