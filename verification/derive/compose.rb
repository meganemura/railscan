# frozen_string_literal: true
require_relative "inventory"
require "open3"
require "fileutils"

root,base,out,*lost = ARGV
Dir.mkdir(out)
dst = "#{out}/sig"
FileUtils.cp_r(base,dst)
facts = "#{root}/.sigfactory/facts.json"
models = JSON.parse(File.read(facts)).fetch("models").to_h { [_1.fetch("name"),_1] }
rows = Inventory.measure(root,base)
idx = Inventory.index(base)
def unique(xs)
  raise "missing or ambiguous" unless xs.one?
  xs.first
end
def member(idx,owner,name)
  file,m = unique(idx.fetch(["::#{owner}",:instance,name.to_sym]))
  [file,unique(m.overloads).method_type.type]
end
def source(rows,owner,name)
  unique(rows.select { _1[:key] == ["::#{owner}",:instance,name.to_sym] })
end
def field(models,owner,name)
  unique(models.fetch(owner).fetch("attributes").select { _1["name"] == name })
end
def digest(path)
  Digest::SHA256.file(path).hexdigest
end
raise unless member(idx,"Money","cents").last.return_type.to_s == "::Integer"
plans = []
add = lambda do |owner,name,old,ops,deps|
  file,fun = member(idx,owner,name)
  raise unless [old,"untyped"].include?(fun.return_type.to_s)
  old = fun.return_type.to_s
  plans << {owner:owner,name:name,file:file,old:old,ops:ops,deps:deps,
    paths:[{known:(lost & deps).empty?,nilOnly:false,ops:ops}]}
end
common = %w[cast deserialize registration]
[["Order","total"],["LineItem","unit_price"]].each do |owner,name|
  raise unless field(models,owner,name)["type"] == "Money::Type"
  add.call(owner,name,"::Money",[],common+[owner])
end
charge = "Payments::CardCharge"
init = source(rows,charge,"initialize")
amount = source(rows,charge,"amount")
raise unless init[:sha] == amount[:sha] && init[:body] == "@order = order" &&
  init[:params] == ["order"] && init[:types] == ["::Order","void"] &&
  amount[:body] == "@order.total" && amount[:params].empty?
add.call(charge,"amount","::Money",["project"],common+%w[Order slot])
raise unless source(rows,"Order","summary")[:body] == '"#{status}: #{total.cents}"'
add.call("Order","summary","::String",%w[cents format],common+%w[Order cents format])
printer = "#{root}/test/support/receipt_printer.rb"
ast = Prism.parse_file(printer)
raise unless ast.success?
support = []
Inventory.walk(ast.value,"",support)
line = source(support,"ReceiptPrinter","lines")
raise unless line[:params] == ["order"] && line[:body] ==
  "order.line_items.where(quantity: 1).pluck(:sku) + [order.total.cents.to_s]"
raise unless member(idx,"ReceiptPrinter","lines").last.required_positionals.map { _1.type.to_s } == ["::Order"]
raise unless member(idx,"Order","line_items").last.return_type.to_s == "::LineItem::ActiveRecord_Associations_CollectionProxy"
raise unless field(models,"LineItem","sku").values_at("reads","null") == ["::String",false]
raise unless unique(idx.fetch(["::LineItem::ActiveRecord_Relation",:instance,:pluck])).last.location.source.include?("(:sku column) -> ::Array[::String]")
add.call("ReceiptPrinter","lines","untyped",%w[cents format append],common+%w[Order cents format where pluck sku append])
# Expand the registered codec into reachable arms, including the implicit
# nil when neither case matches. Input types and ordinary constructor
# dispatch are still premises. These profiles are deliberately exact.
codec = "Money::Type"
cast = source(rows,codec,"cast")
decode = source(rows,codec,"deserialize")
encode = source(rows,codec,"serialize")
raise unless [cast,decode,encode].all? { _1[:params] == ["value"] }
raise unless cast[:body].lines.map(&:strip) ==
  ["case value","when Money then value","when Integer then Money.new(value)","end"]
raise unless decode[:body] == "value.nil? ? nil : Money.new(Integer(value))"
raise unless encode[:body] == "cast(value)&.cents"
raise unless cast[:types].first == "::Money | ::Integer | nil" &&
  encode[:types].first == cast[:types].first && decode[:types].first == "::Integer | nil"
raise unless source(rows,"Money","initialize")[:types] == ["::Integer","void"]
arms = {"cast"=>[["money",[]],["integer",["new"]],["nil",[]]],
  "deserialize"=>[["integer",["new"]],["nil",[]]]}
add.call(codec,"cast","::Money | nil",[],%w[cast])
add.call(codec,"deserialize","::Money | nil",[],%w[deserialize])
add.call(codec,"serialize","::Integer | nil",["safeCents"],%w[cast cents])
plans.each do |p|
  p[:paths] = (p[:deps] & arms.keys).flat_map do |op|
    arms.fetch(op).map do |seed,prefix|
      {known:(p[:deps] & lost).empty?,nilOnly:false,seed:seed,ops:prefix+p[:ops]}
    end
  end
  raise if p[:paths].empty?
end
# Only these ungrouped sources. The SQL decoder is independent of the
# in-memory cast and defaults. Do not install on arbitrary relations.
extension = "Coupon::OrdersAssociationExtension"
hosts = models.flat_map do |owner,m|
  m.fetch("associations").filter_map do |a|
    next unless Array(a["extensions"]).include?(extension)
    raise unless a.values_at("name","macro","model","held","scoped") == ["orders","has_many","Order",false,false]
    owner
  end
end
raise unless hosts.sort == %w[Coupon GiftCoupon]
orders = unique(models.fetch("Customer").fetch("associations").select { _1["name"] == "orders" })
raise unless orders.values_at("macro","model","held") == ["has_many","Order",false]
raise unless File.readlines("#{root}/app/models/customer.rb").map(&:strip).include?(
  "has_many :orders, -> { order(:placed_at) }, dependent: :destroy, extend: OrderListing")
checkout = source(rows,"Checkout","initialize")
raise unless checkout[:types] == ["::Customer","void"] && checkout[:body] == "@customer = customer"
raise unless source(rows,"Checkout","largest")[:body] == "@customer.orders.maximum(:total)"
raise unless source(rows,extension,"paid_total")[:body] == 'where(status: "paid").sum(:total)'
sql = %w[deserialize registration ungrouped sqlAdapter]
add.call(extension,"paid_total","::Money | 0",[],sql+%w[extension sum])
add.call("Checkout","largest","::Money | nil",[],sql+%w[customer maximum])
plans.last(2).zip(%w[Sum Max]).each do |p,op|
  p[:paths] = ["sqlRows","empty#{op}","none#{op}"].map do |seed|
    construct = %w[sqlRows emptySum].include?(seed)
    {known:(p[:deps] & lost).empty?,nilOnly:false,seed:seed,ops:construct ? ["new"] : []}
  end
end
raise unless (lost - plans.flat_map { _1[:deps] }).empty?
queries = plans.map { _1[:paths] }
known = {known:true,nilOnly:false,ops:["project"]}
queries += [[known,known.merge(known:false)], [known,known.merge(nilOnly:true)], [], [known.merge(ops:["missing"])]]
file = "#{out}/paths.json"
File.write(file,JSON.generate(queries))
log,ok = Open3.capture2("lean","--run","#{__dir__}/Composition.lean",file)
raise log unless ok.success?
answers = JSON.parse(log.lines.last)
raise unless answers.pop(4) == [nil,["::Money?",false],nil,nil]
raise unless answers.size == plans.size
plans.zip(answers).group_by { |p,_| p[:file] }.each do |path,edits|
  text = File.read("#{base}/#{path}")
  edits.map do |p,answer|
    loc = member(idx,p[:owner],p[:name]).last.return_type.location
    p[:type],p[:nil_exception] = answer
    raise if p[:paths].first[:known] && !p[:type]
    # A withdrawn fact must not restore the old non-null reader.
    [loc.start_pos,loc.end_pos,p[:type] || "untyped"]
  end.sort.reverse_each { |a,b,t| text[a...b] = t }
  RBS::Parser.parse_signature(text)
  File.write("#{dst}/#{path}",text)
end
after = Inventory.index(dst)
plans.each do |p|
  raise unless member(after,p[:owner],p[:name]).last.return_type.to_s == (p[:type] || "untyped")
end
result = Inventory.measure(root,dst)
def hashes(dir)
  Dir.glob("**/*.rbs",base:dir).sort.to_h { [_1,digest("#{dir}/#{_1}")] }
end
File.write("#{out}/manifest.json",JSON.pretty_generate(verified:false,lost:lost,plans:plans,
  facts:digest(facts),printer:digest(printer),sources:rows.to_h { [_1[:path],_1[:sha]] },
  imported:hashes(base),outputs:hashes(dst),lean:digest("#{__dir__}/Composition.lean"),
  declarations:result.map { _1.slice(:key,:types,:status,:site,:file) },summary:Inventory.summary(result)))
puts Inventory.summary(result)

# Reparse output positions independently. Keep initializer void and
# all imported slots visible. Add the three external projection targets.
slots = []
observed = []
def slot(id,old,plan,lost)
  return {id:id,prior:old,paths:nil,rule:"import",enabled:false} unless plan
  rule = {"total"=>"reader","unit_price"=>"reader","amount"=>"delegate",
    "summary"=>"summary","lines"=>"lines","cast"=>"cast","serialize"=>"serialize",
    "largest"=>"sqlMax","paid_total"=>"sqlSum","deserialize"=>"deserialize"}.fetch(plan[:name])
  {id:id,prior:old,paths:plan.fetch(:paths),rule:rule,enabled:(lost & plan[:deps]).empty?}
end
rows.zip(result).each do |before,current|
  raise unless before.values_at(:key,:site,:sha) == current.values_at(:key,:site,:sha)
  owner,kind,name = before[:key]
  before.fetch(:types).each_with_index do |t,i|
    id = JSON.generate([owner,kind,name,i])
    plan = plans.find { |p| kind == :instance && i == before[:types].size-1 &&
      "::#{p[:owner]}" == owner && p[:name] == name.to_s }
    slots << slot(id,t,plan,lost)
    observed << [id,current.fetch(:types).fetch(i)]
  end
end
raise unless slots.size == 136 && slots.count { _1[:paths] } == 7
plans.values_at(0,1,4).each do |p|
  id = JSON.generate([p[:owner],p[:name],"external"])
  slots << slot(id,p[:old],p,lost)
  observed << [id,member(after,p[:owner],p[:name]).last.return_type.to_s]
end
batch = {slots:slots,observed:observed}
i = slots.index { _1[:paths] && JSON.parse(_1[:id]).first == "::Payments::CardCharge" }
stale = observed.dup
stale[i] = [slots[i][:id],"::Money"]
tests = [batch,batch.merge(observed:stale),batch.merge(observed:observed.drop(1)),
  batch.merge(observed:observed.reverse),batch.merge(slots:slots+[slots.first],observed:observed+[observed.first])]
# Removing the two nil exits leaves String as the normal result.
# Also remove only the final nil exit, retaining the same exception flag.
j = slots.index { _1[:rule] == "summary" }
[slots[j][:paths].reject { _1[:seed] == "nil" },slots[j][:paths][0...-1],nil].each do |paths|
  gap = slots.dup
  gap[j] = slots[j].merge(paths:paths)
  tests << batch.merge(slots:gap)
end
cert = "#{out}/batch.json"
File.write(cert,JSON.generate(tests))
log,ok = Open3.capture2("lean","--run","#{__dir__}/Composition.lean","check",cert)
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]+[false]*7
