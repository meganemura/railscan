require_relative "mint_replay"
require "open3"
app,base,out=ARGV
pin("tmp/r91/tx8/inventory.rb","8f31f6efe3896bd893dcea8ebdfb107ccd934c5828fe2dde3a1d60a9d14ecbbc")
pin("tmp/r91/tx8/lower.rb","ec560dafdb59c12e21996868a102b72987491db5e80de537b34cb64ecab413e1")
require File.expand_path("tmp/r91/tx8/lower.rb")
pin("tmp/r91/rails/head.rb","bcdda86dad7ccf0d363ab693e43188d37b5faac4aa0221c9939a605ccf179b17")
rows=JSON.parse(pin("#{base}/decoded.json","45442b25d8cb85ba5c7f76bc2a077d1599d4414e8036325a360566c3083461c7"))
pins={"concerns/authentication"=>"49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755",
      "oauth/revocations_controller"=>"6f83151d05bf9a6ec0f054dc05a9e61875f361e21fcf15fb569cc56323f363f6"}
good=[]
by_id={}
bad=[]
pins.each do |path,sha|
  raw=pin("#{app}/app/controllers/#{path}.rb",sha)
  Inventory.walk(Prism.parse(raw).value) do |d,o,single|
    hits=rows.select{|r|r["key"]==["::"+o,single.to_s,d.name.to_s,"return"] && r["type"]=="true" && r["status"]=="same"}
    next if hits.empty?
    raise unless hits.one?
    r=hits.first
    decl=RBS::Parser.parse_signature(File.read("#{base}/sig/#{r["path"]}")).last
    ms=decl.select{|c|c.name.to_s=="::"+o}.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select{|m|m.name==d.name && m.kind==:instance}
    raise unless ms.one? && ms.first.overloads.one?
    ty=ms.first.overloads.first.method_type.type.return_type.to_s
    tree=JSON.parse(JSON.generate(Lower.new(sha).expr(d.body)))
    allowed=r["line"]==124 ? %w[head request_full_access] : %w[head]
    sites=[]
    walk=lambda do |t|
      op,arg,xs=t.fetch("node").fetch_values("op","arg","xs")
      if op=="call" && allowed.include?(arg.split(":")[-2]) && xs.first.dig("node","op")=="self"
        sites<<arg
      end
      xs.each{|x|walk.call(x)}
    end
    walk.call(tree)
    raise unless sites.size==allowed.size
    good<<[sites,[tree,ty]]
    by_id[r["line"]]=good.last
    sites.each{|k|bad<<[sites-[k],[tree,ty]]}
    bad<<[sites,[tree,"false"]]
    early={"node"=>{"op"=>"return","arg"=>"","xs"=>[{"node"=>{"op"=>"nil","arg"=>"","xs"=>[]}}]}}
    bad<<[sites,[{"node"=>{"op"=>"seq","arg"=>"","xs"=>[early,tree]}},ty]]
  end
end
raise unless good.size==3
Dir.mkdir(out)
file="#{out}/cases.json"
File.write(file,JSON.generate(good+bad))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"HeadPaths.lean"),file)
puts log
raise unless status.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*3+[false]*10
source,(callee,src_ty)=by_id.fetch(122)
target,(caller,tgt_ty)=by_id.fetch(124)
direct,forwarded=target.partition{|k|k.split(":")[-2]=="head"}
raise unless forwarded.one? && direct.one?
pair={heads:source+direct,site:forwarded.first,callee:callee,caller:caller,sourceType:src_ty,targetType:tgt_ty}
cases=[pair,pair.merge(heads:direct),pair.merge(heads:source),pair.merge(heads:source+target),
       pair.merge(sourceType:"nil"),pair.merge(targetType:"nil"),pair.merge(callee:caller)]
file="#{out}/linked.json"
File.write(file,JSON.generate(cases))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"HeadPaths.lean"),file,"linked")
puts log.lines.last
raise unless status.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]+[false]*6
