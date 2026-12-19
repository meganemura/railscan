# frozen_string_literal: true
require_relative "record_fold"
require_relative "count_region"
require_relative "tx_normal"

module BatchFold
  module_function

  def empty?(node)
    Prism::HashNode === node && node.elements.empty?
  end

  def shape(fn,owner)
    return unless Prism::SelfNode === fn.receiver && Prism::StatementsNode === fn.body
    ops = fn.body.body
    guard = nil
    if Prism::IfNode === ops.first
      guard = ops.first
      return unless guard.statements&.body&.one?
      arm = guard.statements.body.first
      if guard.subsequent
        return unless ops.one? && empty?(arm) && Prism::ElseNode === guard.subsequent
        ops = guard.subsequent.statements&.body
      else
        return unless Prism::ReturnNode === arm && arm.arguments&.arguments&.one? && empty?(arm.arguments.arguments.first)
        ops = ops.drop(1)
      end
      stack = [guard.predicate]
      stack.each do |n|
        return unless Prism::LocalVariableReadNode === n || Prism::OrNode === n ||
          (CountRegion.ordinary?(n) && [:empty?,:nil?].include?(n.name) && !n.arguments)
        stack.concat(n.compact_child_nodes)
      end
    end
    return unless ops && [2,3].include?(ops.size)
    bind,call,last = ops
    return unless Prism::LocalVariableWriteNode === bind && Prism::CallNode === call && !call.safe_navigation? &&
      Prism::BlockNode === call.block
    if last
      return unless empty?(bind.value) && RecordFold.local?(last,bind.name) && call.name == :find_each && !call.arguments
      params = call.block.parameters
      return unless Prism::BlockParametersNode === params && params.locals.empty? &&
        params.parameters&.requireds&.one? && params.parameters.compact_child_nodes == params.parameters.requireds &&
        Prism::RequiredParameterNode === params.parameters.requireds.first
      receiver = call.receiver
      item = params.parameters.requireds.first.name
      return if item == bind.name
    else
      return unless RecordFold.local?(call.receiver,bind.name) && call.name == :each_with_object
      receiver = bind.value
    end
    select = nil
    if CountRegion.ordinary?(receiver) && receiver.name == :select
      select = receiver
      return unless select.arguments && select.arguments.arguments.all? { Prism::SymbolNode === _1 }
      receiver = select.receiver
    end
    return unless CountRegion.filter?(receiver) && (!receiver.receiver ||
      (Prism::ConstantReadNode === receiver.receiver && receiver.receiver.name.to_s == owner))
    return unless receiver.arguments.arguments.first.elements.all? do |pair|
      Prism::AssocNode === pair && Prism::SymbolNode === pair.key &&
        (Prism::NilNode === pair.value || (Prism::LocalVariableReadNode === pair.value && pair.value.name != bind.name))
    end
    {call:,where:receiver,select:,item:,memo:bind.name,guard:guard&.location&.start_offset}
  end

  def derive(fn,model,rows,boot)
    owner = model.fetch("name")
    plan = shape(fn,owner) or return
    call,filter,select = plan.values_at(:call,:where,:select)
    cols = select ? select.arguments.arguments.map(&:unescaped) : model.fetch("attributes").map { _1["name"] }
    edges = [[filter,"::#{owner}.where"]]
    edges << [select,"::#{owner}::ActiveRecord_Relation#select"] if select
    if plan[:item]
      edges << [call,"::#{owner}::ActiveRecord_Relation#find_each"]
      fact = RecordFold.record_write(call,model,cols,"ActiveRecord::Batches#find_each",plan[:item],plan[:memo],saved:true,depth:1)
    else
      edges << [call,"::Enumerable#each_with_object"]
      fact = RecordFold.derive(call,model,cols,"Enumerable#each_with_object",saved:true)
    end
    return unless fact && boot
    write = call.block.body.body.first
    edges << [write,"::Hash#[]="]
    reads = [write.arguments.arguments.first]+write.arguments.arguments.last.elements.map(&:value)
    reads.each { edges << [_1,"::#{owner}##{_1.name}"] }
    dispatch = edges.map { |site,target| TxNormal.match(site,rows,target) or return }
    fact.merge(boot:,edges:dispatch,method_sha:Digest::SHA256.hexdigest(fn.slice),empty:plan[:guard],
      premise:"ordinary model relation and iteration, saved projected rows, no alternate writes or mutations")
  end
end

module BatchFold
  def self.lookup(fn,owner,proof,rows)
    return unless Prism::SelfNode === fn.receiver && !fn.parameters &&
      Prism::StatementsNode === fn.body && fn.body.body.one?
    read = fn.body.body.first
    return unless CountRegion.ordinary?(read) && read.name == :[] && read.arguments&.arguments&.one? &&
      Prism::IntegerNode === read.arguments.arguments.first
    call = read.receiver
    return unless CountRegion.ordinary?(call) && !call.receiver && call.arguments&.arguments&.one?
    arg = call.arguments.arguments.first
    return unless Prism::ArrayNode === arg && arg.elements.all? { Prism::IntegerNode === _1 }
    producer = proof[call.name] or return
    edge = TxNormal.match(call,rows,"::#{owner}.#{call.name}") or return
    lookup = TxNormal.match(read,rows,"::Hash#[]") or return
    hash = RBS::Parser.parse_type(producer[:result])
    return unless hash.name.to_s == "::Hash" && hash.args.first.to_s == "::Integer" && RBS::Types::Record === hash.args.last
    {result:"#{hash.args.last}?",from:call.name,edges:[edge,lookup],boot:producer[:boot],
      requires:"ordinary nil-default hash, exact producer and no intervening mutation",verified:false}
  end
end
