# frozen_string_literal: true
require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"

# Path-sensitive finite domain. Unknown expressions reject the whole
# derivation. A nil arithmetic receiver instead records an exceptional exit.
class RowPair
  class Unsupported < StandardError; end
  class Exceptional < StandardError; end
  attr_reader :exceptions
  def initialize(columns,constants,relations)
    @columns,@constants,@relations = columns,constants,relations
    @exceptions = []
  end

  def eval_expr(node,env)
    case node
    when Prism::IntegerNode then :int
    when Prism::LocalVariableReadNode then env.fetch(node.name)
    when Prism::ConstantReadNode then @constants.fetch(node.name)
    when Prism::ParenthesesNode
      raise Unsupported unless node.body.body.one?
      eval_expr(node.body.body.first,env)
    when Prism::OrNode
      left = eval_expr(node.left,env)
      left==:nil ? eval_expr(node.right,env) : left
    when Prism::CallNode
      raise Unsupported if node.block || node.safe_navigation?
      args = node.arguments&.arguments || []
      return :relation if !node.receiver && args.empty? && @relations.include?(node.name)
      raise Unsupported unless node.receiver
      obj = eval_expr(node.receiver,env)
      if obj==:relation
        raise Unsupported unless args.one?
        case node.name
        when :excluding
          return :relation if eval_expr(args.first,env)==:array
        when :offset,:limit
          return :relation if eval_expr(args.first,env)==:int
        when :minimum,:maximum,:pluck
          raise Unsupported unless Prism::SymbolNode === args.first && @columns.include?(args.first.unescaped)
          return :rows if node.name==:pluck
          return env.fetch(:_aggregate)
        end
      end
      return :int if args.empty? && ((obj==:array && node.name==:count) || (obj==:int && node.name==:succ))
      if args.one? && %i[+ - * <].include?(node.name)
        rhs = eval_expr(args.first,env)
        raise Exceptional if obj==:nil
        raise Unsupported unless ([obj,rhs]-[:int,:float]).empty?
        return :predicate if node.name==:<
        return [obj,rhs].include?(:float) ? :float : :int
      end
      raise Unsupported
    else
      raise Unsupported
    end
  end

  def run(nodes,env)
    nodes.each do |n|
      case n
      when Prism::LocalVariableWriteNode
        env[n.name] = eval_expr(n.value,env)
      when Prism::LocalVariableOrWriteNode
        env[n.name] = eval_expr(n.value,env) if env.fetch(n.name)==:nil
      when Prism::MultiWriteNode
        raise Unsupported unless n.lefts.size==2 && !n.rest && n.rights.empty? &&
          n.lefts.all? { Prism::LocalVariableTargetNode === _1 } && eval_expr(n.value,env)==:rows
        n.lefts.each_with_index { |target,i| env[target.name] = i<env.fetch(:_length) ? :float : :nil }
      else
        raise Unsupported
      end
    end
  end

  def infer(fn,params)
    return unless Prism::StatementsNode === fn.body
    return if fn.breadth_first_search { |n| n.respond_to?(:name) && %i[_aggregate _length].include?(n.name) }
    pre,branch,result,*rest = fn.body.body
    return unless rest.empty? && Prism::IfNode === branch && Prism::ElseNode === branch.subsequent &&
      Prism::ArrayNode === result && result.elements.size==2
    # One independently nullable aggregate per branch, one projected pair.
    paths = [branch.statements,branch.subsequent.statements]
    paths.each do |path|
      nodes = [path]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      calls = nodes.grep(Prism::CallNode).map(&:name)
      return if calls.count { %i[minimum maximum].include?(_1) }>1 || calls.count(:pluck)>1
    end
    normal = []
    paths.each_with_index do |path,index|
      [0,1,2].product([:float,:nil]).each do |size,agg|
        env = params.merge(_length:size,_aggregate:agg)
        run([pre],env)
        raise Unsupported unless eval_expr(branch.predicate,env)==:predicate
        begin
          run(path.body,env)
          normal << result.elements.map { eval_expr(_1,env) }
        rescue Exceptional
          @exceptions << [index,size,agg]
        end
      end
    end
    normal.uniq
  rescue Unsupported, KeyError
    nil
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,path,rel,model_rel,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |file,sha|
    src = File.read(File.join(app,file))
    raise unless Digest::SHA256.hexdigest(src)==sha
    [file,src]
  end
  mod = Prism.parse(texts.fetch(path)).value.statements.body.first
  owner = mod.constant_path.slice
  entries = data.fetch("evidence").select { _1["key"].first==owner && _1["origin"].is_a?(Hash) && _1["origin"]["rest_entry"] }
  raise unless entries.one?
  entry = entries.first
  proof = entry.dig("origin","rest_entry")
  model = proof.fetch("model")
  table = proof.fetch("table")
  fns = mod.body.body.grep(Prism::DefNode)
  caller_fn = fns.find { _1.name.to_s==entry["key"].last }
  args = caller_fn.parameters
  pos = args.requireds.first.name
  kw = args.keywords.first.name
  raise unless entry["after"].start_with?("(::Integer #{pos}, ?#{kw}: ::Array[#{model}])")
  outer = caller_fn.body.body.first
  raise unless caller_fn.body.body.one? && Prism::CallNode === outer && !outer.receiver && !outer.block.parameters
  build,destructure = outer.block.body.body
  raise unless Prism::LocalVariableWriteNode === build && build.value.slice=="[ self, *#{kw} ]"
  raise unless Prism::MultiWriteNode === destructure
  call = destructure.value
  raise unless Prism::CallNode === call && !call.receiver && !call.block && call.arguments.arguments.one?
  pairs = call.arguments.arguments.first.elements
  raise unless pairs.size==2 && pairs.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key && Prism::LocalVariableReadNode === _1.value }
  actual = pairs.to_h { [_1.key.unescaped.to_sym,_1.value.name] }
  raise unless actual.values.sort==[pos,build.name].sort
  fn = fns.find { _1.name==call.name } or raise
  raise unless texts.values.sum { _1.scan(Regexp.new(Regexp.escape(fn.name.to_s))).size }==2
  raise unless fn.parameters.requireds.empty? && fn.parameters.keywords.map(&:name)==actual.keys
  env = actual.transform_values { _1==pos ? :int : :array }
  relations = data["evidence"].filter_map do |e|
    next unless e["key"].first==model.delete_prefix("::") && e["after"].end_with?(" -> #{model}::ActiveRecord_Relation")
    e["key"].last.to_sym if e["origin"].is_a?(Hash) && e["origin"]["concern"]==path
  end
  constants = data.dig("numeric_constants","proof").select { _1["owner"]==owner && _1["kind"]=="::Integer" }.to_h { [_1["name"].to_sym,:int] }
  schema = texts.fetch("db/schema.rb").scan(/^  create_table "#{Regexp.escape(table)}",.*?^  end$/m)
  raise unless schema.one?
  model_sig = File.read(File.join(root,model_rel))
  columns = schema.first.scan(/^    t\.float "(\w+)", null: false$/).flatten.select { |c| model_sig.include?("(:#{c} column) -> ::Array[::Float]") }
  engine = RowPair.new(columns,constants,relations)
  result = engine.infer(fn,env)
  raise unless result && result.sort==[[:float,:float],[:int,:int]]
  sig = File.read(File.join(root,rel))
  old = sig.lines.map(&:chomp).grep(/^  private def #{Regexp.escape(fn.name.to_s)}: /)
  raise unless old.one? && old.first.end_with?(" -> ::Array[untyped]")
  before = old.first
  after = before.dup
  env.each do |k,v|
    after.sub!("#{k}: untyped","#{k}: "+(v==:int ? "::Integer" : "::Array[self | #{model}]")) or raise
  end
  arm = ENV["PAIR_ARM"]
  if arm
    raise unless %w[Integer Float].include?(arm) && !ENV["HOLD_PAIR"]
    after = after.delete_suffix("::Array[untyped]")+"[::#{arm}, ::#{arm}]"
  elsif !ENV["HOLD_PAIR"]
    after = after.delete_suffix("::Array[untyped]")+"([::Integer, ::Integer] | [::Float, ::Float])"
  end
  key = [owner,"instance",fn.name.to_s]
  raise if data["evidence"].any? { _1["key"]==key }
  data["evidence"] << {key:,boot:data["boot"],before:,after:,origin:{path:,depends:entry["key"],site:call.location.start_offset,
    relations:,columns:,constants:,env:,normal:result,exceptional:engine.exceptions,only_for_checker:arm,held:!!ENV['HOLD_PAIR'],
    assumes:"closed private target; ordinary synchronous ungrouped pluck over non-null float, two values or nil padding, standard array spread, no intervening alias mutation, standard numeric operators and no NilClass addition. Withdraw on input, schema, lookup or source change."}}
  puts after
  p engine.exceptions
  sig = sig.sub(before) { after }
  RBS::Parser.parse_signature(sig)
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
