require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={"controllers/pages_controller"=>"e46d0cbb0ac6a7dcee2547288eb2c41d2b8d651ca4390eb6298caf07eafef1c2",
      "controllers/sections_controller"=>"cb341299b15695b455670998da1228c02a0044eb6e345b4edf2c97e786e74dd8",
      "controllers/pictures_controller"=>"2e589f689277e251406d2aa85d82da6923553a55134215e61d7fefadfdddee35",
      "controllers/leafables_controller"=>"613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6",
      "controllers/concerns/set_book_leaf"=>"2e6fd583bc96760cbc69520295c5961bbd7889206b8a031413311ce8b4d61cd6",
      "models/leaf"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca",
      "models/leafable"=>"68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903",
      "models/leaf/editable"=>"f4a1589e01e4eca54021c987a2d6801139aa61159fa5b07fb79861c91aa3e371",
      "models/book"=>"d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329"}
pins.each{|f,h|pin("#{app}/app/#{f}.rb",h)}
a=JSON.parse(pin("#{prior}/decoded.json","f2defa9032c030945e37a91f6b41bff2da79ef3113403593a280fa196910aa61"))
e,d=JSON.parse(pin("#{prior}/certificate.json","82da8beca1cc10eecf0aece6409b58e8ffec64c5b564063d325adcc5ecd12179"))
raise unless e==d
classes={}
Dir.glob("#{app}/app/controllers/**/*.rb").sort.each do |f|
  parsed=Prism.parse_file(f)
  raise unless parsed.success?
  todo=[parsed.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    next unless Prism::ClassNode===n && n.superclass&.slice=="LeafablesController"
    owner=n.constant_path.slice
    defs=n.body.body.grep(Prism::DefNode).select{|x|x.name==:new_leafable}
    raise unless defs.one? && !classes.key?(owner)
    call=defs.first.body.body
    raise unless call.one? && call.first.name==:new && call.first.arguments.slice=="leafable_params"
    classes[owner]=call.first.receiver.slice
  end
end
types=File.read("#{app}/app/models/leafable.rb")[/TYPES = %w\[([^\]]+)\]/,1].split
raise unless classes.values.sort==types.sort
rules={}
[798,813,864].each do |i|
  owner=a[i-2]["key"].first.delete_prefix("::")
  raise unless a[i-3]["key"]==["::"+owner,"false","leafable_params","return"] && a[i-3]["type"]=="::ActionController::Parameters"
  rules[i]=["::"+classes.fetch(owner),i-1,1001]
end
union=rules.values.map(&:first).join(" | ")
rules.merge!({421=>["(#{union})",798,813,864,1002],157=>[union,798,813,864,1003],
  889=>["(#{union} | nil)",888,1004],364=>["#{union} | nil",1004],
  365=>["(#{union} | nil)",364,1005]})
log,ok=Open3.capture2e("lean",File.join(__dir__,"DelegateJoin.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,classes:classes,rules:rules,
  assumptions:{1001=>"standard single-record new with non-array params",1002=>"closed dispatch, base raises",
  1003=>"only these classes supplied to press including demo and tests",1004=>"delegated association values constrained to declared classes or nil, no other private callers",
  1005=>"dup preserves nominal class and tap returns receiver without break"},
  withdrawal:"change to class inventory, association contents, callers or API invalidates overlay"}))
apply_overlay(prior,out,a,e,d,rules)
