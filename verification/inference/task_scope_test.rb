# frozen_string_literal: true
require_relative "task_scope"

def steps(code)
  tree = Prism.parse(code)
  raise unless tree.success?
  TaskScope.steps(tree.value.statements.body.first)&.map(&:first)
end
raise unless steps('joins("LEFT JOIN t ON ...").where("t.id IS NULL")') == %i[joins where]
raise unless steps('left_outer_joins(:orders).where("orders.id IS NULL").distinct') == %i[left_outer_joins where distinct]
['where','joins(:orders).where','joins(:orders).where.not(id: nil)','joins(:orders).first',
 'joins(:orders).distinct(false)','other.joins(:orders)','joins(dynamic)','joins(:orders)&.distinct',
 'joins(:orders).where("id = #{id}")'].each { |value| raise value if steps(value) }
app = ARGV.fetch(0)
dir = "#{app}/sig/sigfactory"
row = Inventory.measure(app,dir).find { _1[:key] == ["::Coupon",:singleton,:eligible] }
index = Inventory.index(dir)
model = JSON.parse(File.read("#{app}/.sigfactory/facts.json"))["models"].find { _1["name"] == "Coupon" }
raise unless TaskScope.derive(row,model,index)
raise if TaskScope.derive(row,model.merge("associations"=>[]),index)
proof = TaskScope.derive(row,model,index)
model["associations"].each { _1["held"] = true }
raise if TaskScope.derive(row,model,index)
site = {"line"=>row[:site].first,"sha"=>row[:sha],"path"=>row[:path]}
peer = {"site"=>site,"runtime"=>site.merge("original"=>"eligible","file"=>"/app/#{row[:path]}"),
  "owner"=>"Coupon","method"=>"self.eligible","type"=>proof[:relation],"keys"=>[],
  "chain"=>%w[left_outer_joins where distinct],
  "deps"=>%w[relation_methods Coupon.eligible query.left_outer_joins query.where query.distinct]}
raise unless RelationOrigin.match([peer],row,proof)
[[],[peer,peer],[peer.merge("reason"=>"revoked")],[peer.merge("keys"=>["id"])],
 [peer.merge("runtime"=>peer["runtime"].merge("sha"=>"old"))],
 [peer.merge("site"=>site.merge("line"=>0))],[peer.merge("deps"=>[])]].each do |facts|
  raise if RelationOrigin.match(facts,row,proof)
end
