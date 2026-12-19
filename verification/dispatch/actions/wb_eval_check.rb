require "prism"
require "json"
require "digest"
root,out,*paths=ARGV
raise unless paths.size==4
proofs=paths.each_slice(2).with_index.map do |(report,delta),idx|
  changes=JSON.parse(File.read(delta))
  raise unless changes.fetch("gains").size==10 && changes.except("gains").values.all?(&:empty?)
  files=JSON.parse(File.read(report)).fetch("files")
  changes["gains"].map do |f,start,finish,name|
    raise unless name=="class_methods"
    text=File.read(File.join(root,f))
    parse=Prism.parse(text)
    raise unless parse.success?
    call=parse.value.breadth_first_search{|n|Prism::CallNode===n && n.name==:class_methods && [n.location.start_line,n.location.start_column]==start.values_at("line","column")}
    raise unless !call.receiver && Prism::BlockNode===call.block
    loc=idx.zero? ? call.message_loc : call.location
    raise unless [loc.end_line,loc.end_column]==finish.values_at("line","column")
    body=call.block.body.body
    raise unless body.all?{|n|Prism::DefNode===n || (Prism::CallNode===n && n.name==:private && !n.arguments && !n.block)}
    raise unless Prism::DefNode===body.last
    hits=files.find{|r|r["path"]==f}["calls"].select{|c|c.values_at("start","end","method_name")==[start,finish,name]}
    raise unless hits.size==1 && hits.first.values_at("kind","method_decls","return_type")==["typed",["::ActiveSupport::Concern#class_methods"],"::Symbol"]
    [f,start,body.last.location.start_line,Digest::SHA256.hexdigest(text)]
  end.sort_by(&:to_s)
end
raise unless proofs.first==proofs.last
mod=Module.new
raise unless mod.module_eval{def example; 1; end}==:example
raise unless mod.module_eval{def another; 1; end; 17}==17
raise unless mod.module_eval{|receiver|receiver.equal?(self) && self.equal?(mod)}
File.write(out,JSON.generate({rows:proofs.first,verified:false,rename:false}))
