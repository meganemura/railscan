# frozen_string_literal: true
require_relative "delivery_state"

# Consume ④ GroupDelivery's applied edits. Recheck default semantics from
# source: neither the RBS return nor a plan proves the missing-key value.
module GroupBridge
  module_function
  def solve(root,prior,report,delivery,index,methods)
    flow = DeliveryState.new(root,controllers:true,prior:prior)
    boot = Digest::SHA256.file("#{root}/.sigfactory/facts.json").hexdigest
    return [{},[]] unless [report["facts_sha"],delivery["boot"],index["boot"],methods["boot"]].all? { _1 == boot }
    return [{},[]] unless delivery["verified"] == false && delivery["rename"] == false
    return [{},[]] unless report["state"] == report["updated"]
    rows = flow.rows
    positions = report.fetch("positions")
    models = flow.facts.fetch("models")
    values = {}
    origins = []
    delivery.fetch("plans").group_by { _1["key"] }.each do |key,plans|
      next unless plans.one? && key[1] == false
      plan = plans.first
      type = plan.fetch("type")
      next unless delivery.fetch("edits").select { _1.first == key } == [[key,nil,type]]
      next unless methods.fetch("methods").select { _1["key"] == key }.then { _1.one? && !_1.first["result"] }
      defs = rows.select { |r| r[:key] == [key.first,:instance,key.last.to_sym] }
      next unless defs.one?
      row = defs.first
      next unless row[:types]&.last == type && row.values_at(:path,:sha) == plan.values_at("path","sha")
      next unless report["sources"][row[:path]] == row[:sha]
      state,proof = GroupTap.solve([row],models,positions,accepted:{row[:key]=>type})
      next unless proof.one? && state.values == [type]
      origin = proof.first
      name = "::#{origin[:model]}"
      col = origin[:column]["name"]
      target = "#{name}::ActiveRecord_Relation#group"
      ids = [target,"group-result:#{name}","count","column:#{name}.#{col}"]
      next unless plan["ids"] == ids && plan["group"] == [":#{col}"]
      edge = plan.fetch("edges").first
      next unless edge && edge["hold"] == [] && edge["candidates"] == [target]
      loc = origin[:filters].last&.first
      next unless loc && edge["site"] == [row[:path],row[:sha],*loc.drop(1)]
      next unless index.fetch("rows").select { _1["site"] == edge["site"] } == [edge]
      values.merge!(state)
      origins << origin.merge(upstream:{boot:,ids:,edge:,assumes:delivery.fetch("assumes"),key:})
    end
    group = {group: :group_tap,conflicts:[],claims:values.to_a,origins:}
    GroupProjection.solve(root,rows,flow.facts.fetch("namespaces").group_by { _1["name"] },
      DeliveryPositions.declarations(prior),positions,values,group,models)
  end

  def run(root,prior,report_path,delivery_path,index_path,methods_path)
    report,delivery,index,methods = [report_path,delivery_path,index_path,methods_path].map { JSON.parse(File.read(_1)) }
    return [{},[]] unless delivery["index"] == Digest::SHA256.file(index_path).hexdigest &&
      delivery["methods"] == Digest::SHA256.file(methods_path).hexdigest
    solve(root,prior,report,delivery,index,methods)
  end
end

if $PROGRAM_NAME == __FILE__
  abort "root prior-sig report delivery index methods" unless ARGV.size == 6
  claims,proof = GroupBridge.run(*ARGV)
  dependencies = ARGV.drop(2).map { |path| Digest::SHA256.file(path).hexdigest }
  signatures = Dir.glob("#{ARGV[1]}/**/*.rbs").sort.map { |f| [f.delete_prefix("#{ARGV[1]}/"),Digest::SHA256.file(f).hexdigest] }
  puts JSON.pretty_generate({verified:false,rename:false,claims:claims.to_a,proof:,dependencies:,
    prior:Digest::SHA256.hexdigest(JSON.generate(signatures)),requires:"same boot and exact prior checker report; revoke on any changed input"})
end
