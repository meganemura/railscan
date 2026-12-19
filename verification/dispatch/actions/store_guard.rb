require_relative "cache_store_paths"
root,prior,out=ARGV
raise if File.exist?(out)
data,proof=[prior+"-methods.json",prior+".json"].map { JSON.parse(File.read(_1)) }
raise unless data["boot"]==proof["boot"]
table=data["methods"].to_h { [_1["key"],_1] }
plans=[]
Dir.glob("app/models/*.rb",base:root).each do |path|
  src=File.read("#{root}/#{path}")
  next unless src.include?("return ")
  cl=Prism.parse(src).value.statements.body.grep(Prism::ClassNode).first
  next unless cl&.body
  sig=prior+"/"+File.basename(path,".rb")+".rbs"
  next unless File.file?(sig)
  cl.body.body.grep(Prism::DefNode).each do |fn|
    next unless Prism::StatementsNode===fn.body && !fn.receiver
    key=["::"+cl.constant_path.slice,false,fn.name.to_s]
    next unless table.dig(key,"result")==false
    assign,guard,last=fn.body.body
    next unless fn.body.body.size==3 && Prism::LocalVariableWriteNode===assign && Prism::IfNode===guard && last.slice=="true"
    next unless !guard.subsequent && guard.statements.body.size==1 && AssociationGuard.nodes(fn,Prism::ReturnNode).size==1
    ret=guard.statements.body.first
    next unless Prism::ReturnNode===ret && ret.arguments&.arguments&.size==1
    send=ret.arguments.arguments.first
    next unless Prism::CallNode===send && send.receiver.is_a?(Prism::CallNode) && send.call_operator=="." && !send.arguments
    pred=proof["active"].find { _1["name"]+"?"==send.name.to_s }
    next unless pred && File.read(sig).lines.any? { _1.strip=="def #{send.receiver.slice}: () -> #{pred["owner"]}" }
    plans << {change:[key,nil,"bool"],path:,sha:Digest::SHA256.hexdigest(src),guard:guard.slice,pred:,ids:pred["ids"]+[key.first+"#"+send.receiver.slice]}
  end
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,boot:data["boot"],verified:false,rename:false,assumptions:proof["assumptions"]+["ordinary receiver reader contract, stable dispatch, no other nonlocal return"]}))
p changes
