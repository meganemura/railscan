# frozen_string_literal: true
require_relative "batch_replay"

# A projection is a fact about one operand on a normal path. It cannot
# stand in for the complete record, or authorize a signature for its reader.
module BatchProjection
  module_function

  def analyze(source,schema,table,model,boot,rows,run_boot)
    results = BatchReplay.check(source,schema,table,model,boot,rows,run_boot) or return
    parsed = Prism.parse(source).value
    defs = parsed.statements.body.grep(Prism::ClassNode).select { _1.name.to_s == model["name"] }
      .flat_map { _1.body.body.grep(Prism::DefNode) }.select(&:receiver)
    results.map do |row|
      entry = row.slice(:name,:line,:source,:schema,:table,:boot,:verified).merge(fields:{},blocked:row[:problems])
      witness = row[:schema_fact]
      next entry unless witness && !row[:problems].include?(:multiple_definitions)
      fn = defs.find { _1.name == row[:name] }
      plan = BatchFold.shape(fn,model["name"])
      block = plan[:call].block
      next entry unless Prism::BlockParametersNode === block.parameters && block.parameters.locals.empty?
      if !plan[:item]
        args = plan[:call].arguments&.arguments
        next entry unless args&.one? && BatchFold.empty?(args.first)
        next entry unless block.parameters.parameters.requireds.map(&:name).uniq.size == 2
      end
      write = block.body.body.first
      key,record = write.arguments.arguments
      owner = "::#{model.fetch("name")}"
      sites = [[plan[:where],"#{owner}.where"]]
      sites << [plan[:select],"#{owner}::ActiveRecord_Relation#select"] if plan[:select]
      sites << [plan[:call],plan[:item] ? "#{owner}::ActiveRecord_Relation#find_each" : "::Enumerable#each_with_object"]
      sites << [write,"::Hash#[]="]
      reads = [key]+record.elements.map(&:value)
      reads.each { sites << [_1,"#{owner}##{_1.name}"] }
      edges = sites.map { |site,target| TxNormal.match(site,rows,target) }
      next entry unless edges.all?
      entry[:edges] = edges
      entry[:requires] = "fresh map, normal return, pure projected readers, no alias mutation, standard Hash lookup; each retained reader agrees with saved-row schema"
      valid = lambda do |read|
        name = read.name.to_s
        next if row[:problems].any? { |problem| Array === problem && problem[1] == name }
        attr = model.fetch("attributes").find { _1["name"] == name }
        next unless attr && attr["type"].to_s.start_with?("ActiveRecord::","ActiveModel::")
        attr.dup.freeze
      end
      key_dep = valid.call(key) or next entry
      record.elements.each_with_index do |pair,index|
        dep = valid.call(pair.value) or next
        column = witness[:dependencies].fetch(index+1)
        type = column.last.fetch(:type)
        entry[:fields][pair.key.unescaped] = {key:key_dep,reader:dep,column:,on_hit:type,
          on_lookup:type.end_with?("?") ? type : "#{type}?",offset:pair.value.location.start_offset}
      end
      entry
    end
  end
end

module BatchProjection
  def self.fetch(source,name,schema,table,model,rows,boot,run_boot)
    projections = analyze(source,schema,table,model,boot,rows,run_boot) or return
    owner = model.fetch("name")
    parsed = Prism.parse(source)
    return unless parsed.success?
    methods = parsed.value.statements.body.grep(Prism::ClassNode).select { _1.name.to_s == owner }.flat_map { _1.body.body.grep(Prism::DefNode) }
    candidates = methods.select { _1.receiver && _1.name == name }
    return unless candidates.one?
    fn = candidates.first
    return unless Prism::SelfNode === fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    access = fn.body.body.first
    return unless Prism::CallNode === access && access.name == :fetch && access.safe_navigation? && !access.block
    keys = access.arguments&.arguments
    return unless keys&.one? && Prism::SymbolNode === keys.first
    receiver = access.receiver
    return unless CountRegion.ordinary?(receiver) && !receiver.receiver && !receiver.arguments
    readers = methods.select { _1.receiver && _1.name == receiver.name }
    return unless readers.one? && Prism::SelfNode === readers.first.receiver && !readers.first.parameters
    body = readers.first.body
    return unless Prism::StatementsNode === body && body.body.one?
    lookup = body.body.first
    return unless CountRegion.ordinary?(lookup) && lookup.name == :[] && lookup.arguments&.arguments&.one?
    return unless Prism::IntegerNode === lookup.arguments.arguments.first
    producer = lookup.receiver
    return unless CountRegion.ordinary?(producer) && !producer.receiver && producer.arguments&.arguments&.one?
    array = producer.arguments.arguments.first
    return unless Prism::ArrayNode === array && array.elements.all? { Prism::IntegerNode === _1 }
    origins = projections.select { _1[:name] == producer.name && _1[:boot] == boot }
    return unless origins.one?
    origin = origins.first
    return unless origin[:source] == Digest::SHA256.hexdigest(source)
    field = origin[:fields][keys.first.unescaped] or return
    edges = [[receiver,"::#{owner}.#{receiver.name}"],[lookup,"::Hash#[]"],[producer,"::#{owner}.#{producer.name}"]]
    evidence = edges.map { |site,target| TxNormal.match(site,rows,target) or return }
    sites = rows.select { _1[:line] == access.message_loc.start_line && _1[:name].to_s == "fetch" }
    return unless sites.one? && [[],["::Hash#fetch"]].include?(sites.first[:reached])
    {result:field[:on_lookup],field:,source:origin[:source],schema:origin[:schema],boot:,edges:origin[:edges]+evidence,
     verified:false,observed_fetch:sites.first[:reached],requires:[origin[:requires],"standard Hash#fetch on fresh exact record, lookup missing yields nil"]}
  end
end
