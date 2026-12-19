require_relative "caller_join"

def check(body,extra="")
  path = "app/controllers/a.rb"
  src = "class A; def run; #{body};end;private;def feed(x);end;end"
  tree = Prism.parse(src)
  raise unless tree.success?
  queue = [tree.value]
  contracts = {}
  pairs = []
  queue.each do |n|
    n.compact_child_nodes.each { queue << _1 }
    next unless Prism::CallNode === n
    decl,type = {feed:["::A#feed","untyped"],active:["::Person.active","::Person::ActiveRecord_Relation"],
      authenticate_by:["::ActiveRecord::Relation#authenticate_by","untyped"],
      find:["::Store.find","(::Person | nil)"],money:["::Store.money","(::Money | nil)"]}[n.name]
    next unless decl
    contracts[AlignedExit.key(decl)] = {types:[type.delete_prefix("(").delete_suffix(")")]}
    hit = {"kind"=>"typed","method_decls"=>[decl],"return_type"=>type}
    pairs << [[n.location.start_offset,n.location.end_offset,n.name.to_s],hit,hit]
  end
  CallerJoin.collect({path=>src,"other"=>extra},[{"path"=>path,"pairs"=>pairs,"sha"=>Digest::SHA256.hexdigest(src)}],contracts)
end
a = "if x=Person.active.authenticate_by(password: p); feed(x); end;"
b = "if y=Store.find; feed(y); end"
raise unless check(a+b).values.first.map { _1[:type] } == ["::Person"]*2
raise unless check(a+b,"send(:feed,nil)").empty?
raise unless check(a+b.sub("find","money")).empty?
raise unless check(a+b.sub("feed(y)","y=nil; feed(y)")).empty?
raise unless check(a+b.sub("if","unless")).empty?
raise unless check(a+b+";feed(nil)").empty?
puts "caller join tests OK"
