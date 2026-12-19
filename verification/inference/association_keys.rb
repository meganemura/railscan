# frozen_string_literal: true
require_relative "histogram"

module AssociationKeys
  module_function

  def extractor(expr,item)
    return unless CountRegion.ordinary?(expr) && !expr.arguments
    normalized = expr.name == :to_s
    field = normalized ? expr.receiver : expr
    return unless CountRegion.ordinary?(field) && !field.arguments && RecordFold.local?(field.receiver,item)
    [field,normalized]
  end

  def shape(fn)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size == 3
    init,each,last = fn.body.body
    return unless Prism::LocalVariableWriteNode === init && BatchFold.empty?(init.value) && RecordFold.local?(last,init.name)
    return unless Prism::CallNode === each && !each.safe_navigation? && each.name == :each && !each.arguments
    return unless CountRegion.ordinary?(each.receiver) && !each.receiver.receiver && !each.receiver.arguments
    item = Histogram.params(each.block,1)&.first or return
    body = each.block.body.body
    return unless [2,3].include?(body.size)
    if body.size == 3
      guard = body.first
      return unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.one? &&
        Prism::NextNode === guard.statements.body.first && !guard.statements.body.first.arguments
      test = guard.predicate
      return unless CountRegion.ordinary?(test) && test.name == :== && test.arguments&.arguments&.one? &&
        Prism::IntegerNode === test.arguments.arguments.first && extractor(test.receiver,item)
    end
    seed,inc = body.last(2)
    return unless Prism::IndexOrWriteNode === seed && Prism::IndexOperatorWriteNode === inc && inc.binary_operator == :+
    reads = [seed,inc].each_with_index.map do |n,i|
      return unless Prism::LocalVariableReadNode === n.receiver && n.receiver.name == init.name && n.receiver.depth == 1
      return unless Prism::IntegerNode === n.value && n.value.value == i && n.arguments&.arguments&.one? && !n.block
      extractor(n.arguments.arguments.first,item) or return
    end
    return unless reads.map { |field,norm| [field.name,norm] }.uniq.one?
    {each:,reads:,skip:guard&.location&.start_offset}
  end
end

module AssociationKeys
  def self.derive(fn,owner,model,rows,boot)
    plan = shape(fn) or return
    return unless boot
    each = plan[:each]
    target = model.fetch("name")
    field,normalized = plan[:reads].first
    attrs = model.fetch("attributes").select { _1["name"] == field.name.to_s }
    return unless attrs.one? && attrs.first["type"].to_s.start_with?("ActiveRecord::","ActiveModel::")
    key = attrs.first["reads"]
    return unless key&.match?(/\A::(?:String|Integer)\??\z/)
    base = key.delete_suffix("?")
    edges = [[each.receiver,"::#{owner}##{each.receiver.name}"],[each,"::#{target}::ActiveRecord_Associations_CollectionProxy#each"]]
    plan[:reads].each { |reader,_| edges << [reader,"::#{target}##{reader.name}"] }
    if normalized
      each.block.body.body.last(2).each do |write|
        op = write.arguments.arguments.first
        hits = rows.select { _1[:line] == op.message_loc.start_line && _1[:name].to_s == "to_s" }
        return unless hits.one? && hits.first[:kind].to_s == "typed"
        reached = hits.first[:reached]
        return unless reached.include?("#{base}#to_s") && (reached-["#{base}#to_s","::NilClass#to_s"]).empty?
      end
    end
    witnesses = edges.map { |site,name| TxNormal.match(site,rows,name) or return }
    output = normalized ? "::String" : "#{base}?"
    {result:"::Hash[#{output}, ::Integer]",key:output,reader:"#{base}?",boot:,witnesses:,skip:plan[:skip],
     sha:Digest::SHA256.hexdigest(fn.slice),verified:false,requires:"stable key across both reads, standard Hash and Integer#+, nullable cached reader, standard String, Integer and NilClass#to_s"}
  end
end

module AssociationKeys
  def self.consumer(fn,producer,fact,owner,rows)
    return unless !fn.parameters && !fn.receiver && Prism::StatementsNode === fn.body && fn.body.body.one?
    return unless fact[:sha] == Digest::SHA256.hexdigest(producer.slice)
    expr = fn.body.body.first
    return unless Prism::CallNode === expr && !expr.safe_navigation? && !expr.arguments
    extra = []
    case expr.name
    when :sum
      return if expr.block
      values = expr.receiver
      return unless CountRegion.ordinary?(values) && values.name == :values && !values.arguments
      read = values.receiver
      extra = [[values,"::Hash#values"],[expr,"::Array#sum"]]
      result = "::Integer"
    when :sort_by
      names = Histogram.params(expr.block,2) or return
      return unless expr.block.body.body.one? && RecordFold.local?(expr.block.body.body.first,names.last)
      read = expr.receiver
      extra = [[expr,"::Enumerable#sort_by"]]
      result = "::Array[[#{fact[:key]}, ::Integer]]"
    else
      return
    end
    return unless CountRegion.ordinary?(read) && !read.receiver && !read.arguments && read.name == producer.name
    edges = [[read,"::#{owner}##{producer.name}"]]+extra
    witnesses = edges.map { |node,target| TxNormal.match(node,rows,target) or return }
    {result:,witnesses:,fact:,verified:false,sha:Digest::SHA256.hexdigest(fn.slice),
     requires:"exact producer, fresh standard Hash, default integer sum including zero, normal sort_by"}
  end
end
