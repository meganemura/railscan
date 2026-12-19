# frozen_string_literal: true
require_relative "delivery_state"
out = ARGV.fetch(0)
root = "#{out}/overlay"
flow = DeliveryState.new(root,controllers:true)
storage = DeliveryPositions.declarations(flow.base)
expected = [["::EditorController",:identity,:other],["::EditorController",:identity,:detached],["::TotalsController",:identity,:override]]
claims,origins = WriteIdentity.solve(flow.rows,storage,{})
raise unless claims.keys.sort == expected.sort
raise unless WriteIdentity.solve(flow.rows*2,storage,{}).first.empty?
restricted = storage.dup
restricted[["::EditorController",:instance,:@item]] = ["::Order"]
raise unless WriteIdentity.solve(flow.rows,restricted,{}).first.keys == [expected.last]
original = flow.rows.find { _1[:key].last == :detached }
["@item = value.to_s","@item = nil","value = nil; @item = value","@item ||= value"].each do |body|
  node = Prism.parse("def detached(value); #{body}; end").value.statements.body.first
  raise unless WriteIdentity.solve([original.merge(node:node)],storage,{}).first.empty?
end
%w[scarp steep].each do |checker|
  file = Dir["#{out}/#{checker}-poly/*/report.json"].max_by { File.basename(File.dirname(_1)).to_i }
  data = JSON.parse(File.read(file))
  raise unless data["state"] == data["updated"]
  saved = data["evidence"].find { _1["group"] == "write_identity" }
  raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([claims.to_a,origins]))
  index = Inventory.index(File.join(File.dirname(file),"sig"))
  expected.each do |owner,_,id|
    mt = index.fetch([owner,:instance,id]).first.last.overloads.first.method_type
    raise unless mt.type_params.map(&:name) == [:Input]
    [mt.type.required_positionals.first.type,mt.type.return_type].each do |type|
      raise unless RBS::Types::Variable === type && type.name == :Input
    end
  end
end
