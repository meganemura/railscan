# frozen_string_literal: true
require "prism"
require "json"
require "digest"
require "fileutils"
require "rbs"

# Evaluate normal numeric outcomes only. Unknowns are not empty sets.
class AggregateMath
  def initialize(constants,relations,columns,scopes,known,grouped:false)
    @constants,@relations,@columns,@scopes,@known = constants,relations,columns,scopes,known
    @grouped = grouped
    @edges = []
  end
  attr_reader :edges

  def infer(n)
    case n
    when Prism::ParenthesesNode
      return unless Prism::StatementsNode === n.body && n.body.body.one?
      infer(n.body.body.first)
    when Prism::IntegerNode then [:int]
    when Prism::FloatNode then [:float]
    when Prism::ConstantReadNode then @constants[n.name]
    when Prism::OrNode
      left = infer(n.left) or return
      return unless (left-[:int,:float,:nil]).empty?
      return left unless left.include?(:nil)
      right = infer(n.right) or return
      (left-[:nil]) | right
    when Prism::CallNode
      return if n.block || n.safe_navigation?
      args = n.arguments&.arguments || []
      if !n.receiver && args.empty?
        value = @relations[n.name] || @known[n.name]
        @edges << [n.name,value] if value
        return value
      end
      if n.attribute_write? && Prism::SelfNode === n.receiver && args.one?
        return unless @columns.include?(n.name.to_s.delete_suffix("="))
        return infer(args.first) # assignment expression returns the RHS
      end
      left = infer(n.receiver) or return
      if left==[:relation]
        return [:relation] if @scopes.include?(n.name) && args.one? && Prism::SelfNode === args.first
        return if @grouped
        if n.name==:count && args.empty?
          @edges << [:count,:ungrouped]
          return [:int]
        end
        if %i[minimum maximum].include?(n.name) && args.one? && Prism::SymbolNode === args.first && @columns.include?(args.first.unescaped)
          @edges << [n.name,args.first.unescaped,:empty_nullable]
          return [:float,:nil]
        end
        return
      end
      return unless (left-[:int,:float]).empty?
      return [:float] if n.name==:to_f && args.empty?
      return unless %i[+ - * /].include?(n.name) && args.one?
      right = infer(args.first) or return
      return unless (right-[:int,:float]).empty?
      @edges << [:division_by_count] if n.name==:/ && Prism::CallNode === args.first && args.first.name==:count
      left.product(right).map { |pair| pair.include?(:float) ? :float : :int }.uniq
    end
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,path,rel,record,table,out = ARGV
  data = JSON.parse(File.read(ledger))
  src,schema = [path,"db/schema.rb"].map do |f|
    s = File.read(File.join(app,f))
    raise unless data.fetch("sources").fetch(f)==Digest::SHA256.hexdigest(s)
    s
  end
  tree = Prism.parse(src)
  raise unless tree.success? && tree.value.statements.body.one?
  mod = tree.value.statements.body.first
  owner = mod.constant_path.slice
  body = mod.body.body
  constants = {}
  body.grep(Prism::ConstantWriteNode).each do |n|
    raise if constants.key?(n.name)
    constants[n.name] = [:int] if Prism::IntegerNode === n.value
  end
  model_sig = File.read(File.join(root,record))
  model = RBS::Parser.parse_signature(model_sig).last.first.name.to_s
  tables = schema.scan(/^  create_table "#{Regexp.escape(table)}",.*?^  end$/m)
  raise unless tables.one?
  cols = tables.first.scan(/^    t\.float "(\w+)"/).flatten.select do |col|
    model_sig.include?("(:#{col} column) -> ::Float?") && model_sig.include?("def #{col}=:")
  end
  relations = {}
  data["evidence"].each do |e|
    next unless e["key"].first==model.delete_prefix("::") && e["after"].end_with?(" -> #{model}::ActiveRecord_Relation")
    next unless e["origin"].is_a?(Hash) && e["origin"]["concern"]==path
    relations[e["key"].last.to_sym] = [:relation]
  end
  scopes = []
  ordered = []
  mod.body.body.grep(Prism::CallNode).select { _1.name==:included }.each do |inc|
    inc.block.body.body.grep(Prism::CallNode).each do |call|
      next unless call.name==:scope
      name,expr = call.arguments.arguments
      next unless Prism::SymbolNode === name && Prism::LambdaNode === expr && expr.body.body.one?
      query = expr.body.body.first
      next unless Prism::CallNode === query && !query.block && !query.safe_navigation?
      if !query.receiver && query.name==:order && query.arguments&.arguments&.all? { Prism::SymbolNode === _1 }
        ordered << name.unescaped.to_sym
        next
      end
      receiver = query.receiver
      next unless query.name==:where && (!receiver || (Prism::CallNode === receiver &&
        !receiver.receiver && !receiver.arguments && !receiver.block && ordered.include?(receiver.name)))

      scopes << name.unescaped.to_sym if model_sig.include?("def #{name.unescaped}: (*untyped, **untyped) -> #{model}::ActiveRecord_Relation")
    end
  end
  known = {}
  held = []
  sig = File.read(File.join(root,rel))
  loop do
    previous = known.size
    body.grep(Prism::DefNode).each do |fn|
      next if held.include?(fn.name) || known.key?(fn.name) || fn.receiver || fn.parameters || !(Prism::StatementsNode === fn.body) || !fn.body.body.one?
      math = AggregateMath.new(constants,relations,cols,scopes,known,grouped:ENV["GROUPED"]=="1")
      types = math.infer(fn.body.body.first)
      next unless types && (types-[:int,:float]).empty? && math.edges.any?
      type = {[:int]=>"::Integer",[:float]=>"::Float",[:float,:int]=>"(::Integer | ::Float)"}.fetch(types.sort)
      key = [owner,"instance",fn.name.to_s]
      next if data["evidence"].any? { _1["key"]==key }
      lines = sig.lines.map(&:chomp).grep(/^  (?:private )?def #{Regexp.escape(fn.name)}: \(\).* -> untyped$/)
      next unless lines.one?
      before = lines.first
      after = before.delete_suffix("untyped")+type
      if math.edges.include?([:division_by_count]) && ENV["TRY_DIVISION"]!="1"
        held << fn.name
        data["held_division"] ||= []
        data["held_division"] << {key:,path:,candidate:after,edges:math.edges,reason:"unresolved count selects BigDecimal; require a compatible divisor contract before projection"}
        next
      end
      sig = sig.sub(before) { after }
      known[fn.name] = types
      puts after
      data["evidence"] << {boot:data["boot"],key:,before:,after:,origin:{path:,table:,schema:data["sources"]["db/schema.rb"],
        contracts:Digest::SHA256.hexdigest(model_sig),constants:,scopes:,edges:math.edges,
        assumes:"standard synchronous ungrouped scope chain, schema matches host; ordinary Float casts and core arithmetic, no constant or method replacement. Withdraw on group, adapter, association, source or signature change."}}
    end
    break if known.size==previous
  end
  raise if File.exist?(out)
  RBS::Parser.parse_signature(sig)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
