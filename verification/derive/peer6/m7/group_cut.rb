require_relative "mint_replay"
require "rbs"
require "fileutils"
require "open3"
graph,prior,out=ARGV
account=ARGV[3]=="account"
digest,drop,size={
  "account"=>["4e88f16d1071821d72ceabdaa3e35e2bdb7a64ec305c33e108061f55dbfe68c3",[501010],29],
  "markdown"=>["3ca0b5710d1ac8d7418a9787d04a069857bc9c74401d950b152da5f1ab27cf0c",[420004],30],
  "redirect"=>["5cedc8ce87026ce4ae1d71c203a5e172690d011bad21433b8296e188fa6cad2e",[750002],8]
}.fetch(ARGV.fetch(3,"markdown"))
rules,cases=JSON.parse(pin("#{graph}/cuts.json",digest))
base=cases.first
cut=cases.find{|c|c["dropIds"]==drop}
if account
  pin("#{ARGV.fetch(4)}/app/models/embed_provider.rb","8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec")
  input=rules.find{|r|r["head"]==319}
  raise unless input["needs"]==[323]
  rule={"head"=>850001,"current"=>true,"needs"=>[],
    "meaning"=>"closed resolve and parse entries, ordinary dispatch, unchanged source pair from resolution to unpack, no rebind"}
  raise if rules.any?{|r|r["head"]==850001}
  rules<<rule
  input["needs"]=[501009,850001]
  close=lambda do |drops|
    live={}
    loop do
      n=live.size
      rules.each{|r|live[r["head"]]=true if r["current"] && !drops.include?(r["head"]) && r["needs"].all?{|i|live[i]}}
      break if n==live.size
    end
    {"dropIds"=>drops,"kept"=>live.keys}
  end
  original=cut
  base=close.call([])
  cut=close.call(drop)
  raise unless (cut["kept"]-original["kept"]).sort==[319,850001,1000319]
  if ARGV[5]=="outputs"
    require_relative "output_graph"
    output_edges(rules)
    size=8
    if ARGV[6]=="nested"
      nested_edges(rules)
      size=18
      drop=drop+[852001,852002]
      if ARGV[7]=="shape"
        receiver_edges(rules)
        size=10
      end
    end
    base=close.call([])
    cut=close.call(drop)
    raise unless ([306,309,315,323,316,307]-cut["kept"]).size==6
    raise unless ([303,321,289,290,291,292]-cut["kept"]).empty?
    if ARGV[6]=="nested"
      frame_cases=[[501010],[501010,852001],[501010,852002]].map{|ids|close.call(ids)}
      raise unless frame_cases.map{|c|c["kept"]&[286,288]}.map(&:sort)==[[286,288],[288],[286]]
      raise unless (cut["kept"]&[286,288]).empty?
      if ARGV[7]=="shape"
        raise unless ([284,287,312,313,342]-cut["kept"]).empty?
        {853001=>[284,287,312,313,342],853002=>[284,313,342],853003=>[287,312],853004=>[342]}.each do |k,loss|
          c=close.call(drop+[k])
          raise unless ([284,287,312,313,342]-c["kept"])==loss
          frame_cases<<c
        end
      end
    end
    extra=[851000,851001,851002].map{|id|close.call(drop+[id])}
    raise unless extra.all?{|c|(c["kept"]&[303,321]).empty?}
  end
  negatives=[850001,501009].map{|k|close.call(drop+[k])}
  raise unless negatives.all?{|c|(c["kept"]&[319,1000319]).empty?}
end
raise unless base["dropIds"].empty? && base["kept"].sort==rules.map{|r|r["head"]}.sort
Dir.mkdir(out)
file="#{out}/cut.json"
traces=[base,cut,base.merge("dropIds"=>drop)]
traces.concat(negatives) if account
traces.concat(extra) if extra
traces.concat(frame_cases) if frame_cases
File.write(file,JSON.generate([rules,traces]))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Withdraw.lean"),file)
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==([true,true,false]+(account ? [true,true] : [])+[true]*(Array(extra).size+Array(frame_cases).size))
lost=base["kept"]-cut["kept"]
groups=rules.select{|r|r["head"]>=1000000 && lost.include?(r["head"])}
remove=groups.flat_map{|g|g.fetch("needs")}.sort
raise unless remove.uniq.size==size && remove.size==size && (lost.select{|i|i<=944}-remove).empty?
rows=JSON.parse(pin("#{prior}/decoded.json",account ? "73e6035dd3171c994ab68e9e1825c3a375413b5597fd0451822165b2c6bd47fe" : "abbde00ca8f4591ebbf29f29d168e3b43efc7c38ca3a363ee1663ca14bcf9033"))
before,copy=JSON.parse(pin("#{prior}/certificate.json",account ? "68ccdfee983009c403ff68891083f8c5b5da16e7b682f637d8ffd47c154b38fc" : "8f7b948ab82edc66491892cbd0d2673407bfa572ed90c4c41bb1e7e0139e000b"))
raise unless before==copy
FileUtils.cp_r("#{prior}/sig",out)
def member(decls,owner,kind,name)
  defs=decls.select{|c|[owner,owner+"::_Record"].include?(c.name.to_s)}.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
  hits=defs.select{|m|m.name.to_s==name && m.kind==(kind=="true" ? :singleton : :instance)}
  raise unless hits.one?
  hits.first
end
groups.each do |g|
  ids=g.fetch("needs")
  row=rows.fetch(ids.first-2)
  key=row.fetch("key").take(3)
  active=rows.select{|r|r["key"].take(3)==key && r["type"]!="untyped"}
  raise unless active.map{|r|r["line"]}.sort==ids.sort
  path=row.fetch("path")
  file="#{out}/sig/#{path}"
  raw=File.read(file)
  m=member(RBS::Parser.parse_signature(raw).last,*key)
  raise unless m.overloads.one?
  mt=m.overloads.first.method_type
  entry=before.find{|b|JSON.parse(b["key"])==[path,*key]}
  raise unless entry["branches"]==[mt.to_s]
  # Only erase the complete payload in this frozen set of single overloads.
  replacement=mt.update(type_params:[]).map_type{|_|RBS::Parser.parse_type("untyped")}.to_s
  loc=mt.location
  raise unless raw[loc.start_pos...loc.end_pos]==loc.source && replacement!=mt.to_s
  raw[loc.start_pos...loc.end_pos]=replacement
  File.write(file,raw)
  entry["branches"]=[replacement]
end
remove.each{|i|rows.fetch(i-2).merge!("type"=>"untyped","decoded"=>"untyped","status"=>"unknown")}
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
parsed={}
copy.each do |row|
  path,owner,kind,name=JSON.parse(row["key"])
  decls=parsed[path] ||= RBS::Parser.parse_signature(File.read("#{out}/sig/#{path}")).last
  defs=decls.select{|c|[owner,owner+"::_Record"].include?(c.name.to_s)}.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
  hits=defs.select{|m|m.name.to_s==name && m.kind==(kind=="true" ? :singleton : :instance)}
  raise row.inspect unless hits.one?
  row["branches"]=hits.first.overloads.map{|o|o.method_type.to_s}
  row["visibility"]=hits.first.visibility.to_s
end
raise unless before==copy
File.write("#{out}/certificate.json",JSON.generate([before,copy]))
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:remove.to_h{|i|[i,["untyped"]]},drop:drop,
  scope:"local counterfactual, earlier dependency edges outside graph; effective.rb and slot_audit.rb required"}))
