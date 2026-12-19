# frozen_string_literal: true
require_relative "setter_tail"

module SetterBridge
  module_function

  def match(rows,node,target)
    loc = node.location
    hits = rows.select do |row|
      _,_,a,b,name = row["site"]
      name == node.name.to_s && a.values_at("line","column") == [loc.start_line,loc.start_column] &&
        b.values_at("line","column") == [loc.end_line,loc.end_column]
    end
    return unless hits.one?
    hit = hits.first
    hit if hit["hold"] == [] && hit["candidates"] == [target] && hit["dependencies"]&.include?("body:#{target}")
  end

  # Consume ④ StringPaths plans only together with the dispatch ledger
  # from which the plans were built. Never use an assignment as a send.
  def derive(source,path,plans,ledger,boot,revoke:nil)
    return [] unless boot && plans["boot"] == boot && ledger["boot"] == boot
    digest = Digest::SHA256.hexdigest(source)
    rows = ledger.fetch("rows").select { _1["site"].first == path }
    return [] unless rows.all? { _1["site"][1] == digest }
    parsed = Prism.parse(source)
    return [] unless parsed.success?
    seeds = plans.fetch("plans").group_by { _1.fetch("key") }
    parsed.value.statements.body.grep(Prism::ClassNode).flat_map do |cl|
      next [] unless Prism::ConstantReadNode === cl.constant_path && Prism::StatementsNode === cl.body
      owner = "::#{cl.constant_path.slice}"
      defs = cl.body.body.grep(Prism::DefNode).reject(&:receiver).group_by(&:name)
      defs.values.filter_map do |group|
        next unless group.one? && Prism::StatementsNode === group.first.body
        fn = group.first
        tail = fn.body.body.last
        next unless Prism::CallNode === tail && tail.arguments&.arguments&.one?
        rhs = tail.arguments.arguments.first
        next unless Prism::CallNode === rhs && defs[rhs.name]&.one?
        key = [owner,false,rhs.name.to_s]
        next unless seeds[key]&.one?
        plan = seeds[key].first
        next unless plan["active"] == true && plan["ids"]&.include?(key.join("/"))
        body = defs[rhs.name].first.body
        next unless Prism::StatementsNode === body
        call = body.body.last
        next unless Prism::CallNode === call && Prism::ConstantReadNode === call.receiver
        parent = ["::#{call.receiver.name}",true,call.name.to_s]
        next unless plan["parent"] == parent && plan["edge"]
        edge = match(rows,call,"#{parent.first}.#{parent.last}")
        next unless edge && edge == plan["edge"]
        hit = match(rows,rhs,"#{owner}##{rhs.name}")
        next unless hit
        dependencies = plan["ids"] | edge["dependencies"] | hit["dependencies"]
        next if revoke && (dependencies.include?(revoke) || %w[unknown reload boot].include?(revoke))
        loc = rhs.location
        target = [owner,rhs.name]
        seed = {type:"::String",origin:{plan:,boot:,hit:,dependencies:}}
        SetterTail.derive(fn,owner,{loc.start_offset=>[target]},{target=>seed})
      end
    end
  end
end
