# frozen_string_literal: true
require_relative "relation_count"
require_relative "count_region"
require_relative "total_count"
module NormalizedCount
  module_function

  def field?(node,field)
    Prism::InstanceVariableReadNode === node && node.name == field
  end

  def normalization(branch,field)
    return unless Prism::IfNode === branch && !branch.subsequent && branch.statements&.body&.one?
    test = branch.predicate
    return unless Prism::CallNode === test && test.name == :is_a? && !test.block && !test.safe_navigation? &&
      field?(test.receiver,field) && test.arguments&.arguments&.one? && test.arguments.arguments.first.slice == "Hash"
    write = branch.statements.body.first
    return unless Prism::InstanceVariableWriteNode === write && write.name == field
    rhs = write.value
    write if Prism::CallNode === rhs && rhs.name == :count && !rhs.block && !rhs.arguments &&
      !rhs.safe_navigation? && field?(rhs.receiver,field)
  end

  def classify(local,field,positions,models,boot=nil)
    covered = []
    evidence = []
    exits = {}
    local.each do |row|
      owner,_,name = row[:key]
      body = row[:node].body
      next unless Prism::StatementsNode === body
      list = body.body
      if ENV["COUNT_TOTAL"] == "1" && (total = TotalCount.classify(row,field,models,positions,boot))
        covered.concat(total.first)
        evidence << total.last
        next
      end
      if ENV["COUNT_REGION"] == "1" && (region = CountRegion.classify(row,field,models,positions,boot))
        covered << region.first
        evidence << region.last
        next
      end
      if (transfer = RelationCount.track(row,positions,models,boot)) && transfer[:covered].first.name == field
        evidence << transfer[:proof]
        covered.concat(transfer[:covered])
        exits[[owner,:return,name]] = "::Integer" if row[:types] == ["untyped"]
        next
      end
      list.each_with_index do |write,i|
        next unless Prism::InstanceVariableWriteNode === write && write.name == field
        if Prism::IntegerNode === write.value
          covered << write
          evidence << [row[:site],write.location.start_offset,:integer]
          exits[[owner,:return,name]] = "::Integer" if list.one? && row[:types] == ["untyped"]
          next
        end
        next if i.zero?
        assign = list[i-1]
        next unless Prism::LocalVariableWriteNode === assign
        group = assign.value
        next unless Prism::CallNode === group && group.name == :group && !group.block && !group.safe_navigation? &&
          Prism::ConstantReadNode === group.receiver && group.arguments&.arguments&.one?
        key = group.arguments.arguments.first
        next unless Prism::SymbolNode === key
        model = models.select { _1["name"] == group.receiver.name.to_s }
        next unless model.one? && model.first.fetch("attributes").any? { _1["name"] == key.unescaped }
        decl = "::#{group.receiver.name}.group"
        next unless ArrayReader.reached?(positions,row[:path],group,decl)
        count = write.value
        next unless Prism::CallNode === count && count.name == :count && !count.arguments && !count.block && !count.safe_navigation?
        copy = count.receiver
        next unless Prism::CallNode === copy && copy.name == :dup && !copy.block && !copy.arguments && !copy.safe_navigation? &&
          Prism::LocalVariableReadNode === copy.receiver && copy.receiver.name == assign.name
        correction = normalization(list[i+1],field)
        next unless correction
        covered.concat([write,correction])
        evidence << [row[:site],write.location.start_offset,correction.location.start_offset,decl,key.unescaped]
        if i == 1 && list.size == 4 && field?(list.last,field) && row[:types] == ["untyped"]
          exits[[owner,:return,name]] = "::Integer"
        end
      end
    end
    [covered,evidence,exits]
  end
end
