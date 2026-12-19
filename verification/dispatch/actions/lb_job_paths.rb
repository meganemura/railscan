require "digest"
require "json"
require "rbs"
require "prism"
root,out=ARGV
raise if File.exist?(out)
held=ENV["HOLD"].to_s.split(",")
report=File.join(root,"base.json")
files=JSON.parse(File.read(report))["files"].select{|f|f["kind"]=="ruby"}
digests=Dir.glob("app/**/*.rb",base:root).to_h{|path|[path,Digest::SHA256.file(File.join(root,path)).hexdigest]}
raise unless digests.keys.sort==files.map{|f|f["path"]}.sort
plans={
  "Comment"=>["comment","0518a5308eb68d3dffe97da2f89ec2c7ded4f0c26e1da233d365bda6dfe7da5a",
    [["comments",57,"5fe2545fd3b8f3ab837f7f2b9c1a91348b1f992dffd014fdb8865fff567955dd","story.comments.build"],
     ["comments",216,"5fe2545fd3b8f3ab837f7f2b9c1a91348b1f992dffd014fdb8865fff567955dd","find_comment:truthy_scalar"]]],
  "Message"=>["message","bbf759e9663879005be67bb751dbdec9bf5dc12ca796e52b72bdcd82403437b9",
    [["messages",62,"0177eef0abefa6f61a6e6f314484ff3e6ac4da4a2b5e70b34d88c9fdec2d7a83","Message.new"]]],
  "ModMailMessage"=>["mod_mail_message","0a54150085fd508c7008c7bdb3d293cb6e849767d936efec0bbfad66134d4e4c",
    [["mod/mail_messages",6,"9d2d42d971231ee2a2ddbffbdc612f8f4f40a6dbac2305defde7d30796df03ba","ModMailMessage.new"],
     ["mod_mail_messages",10,"187d68c39893ab9d481f77e427d68145ed4d8dc7940e8af7fdc72ca5375a43a2","mod_mail.mod_mail_messages.new"]]]
}
Dir.mkdir(out)
ledger=[]
plans.each do |model,(stem,digest,edges)|
  job="Notify#{model}Job"
  name="notify_#{stem}_job"
  job_path="app/jobs/#{name}.rb"
  raise unless digests.fetch(job_path)==digest
  sites=files.flat_map do |file|
    Array(file["calls"]).filter_map do |c|
      next unless c["receiver_type"]=="singleton(::#{job})"
      raise unless file["unchecked"]==[] && c["kind"]=="typed" && c["method_decls"]==["::ActiveJob::Enqueuing::ClassMethods#perform_later"]
      raise unless c["arguments"].map{|a|a["node"]}==["ivar"] && c["keywords"]=={} && c["keyword_splats"]==[]
      [file["path"],c["start"]["line"],c["arguments"].first["type"]]
    end
  end
  raise unless sites.map{|p,l,_|[p,l]}.sort==edges.map{|s,l,h,_|
    path="app/controllers/#{s}_controller.rb"
    raise unless digests[path]==h
    [path,l]
  }.sort
  source=File.read(File.join(root,job_path))
  method=Prism.parse(source).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:perform}
  tail=method.body.body.fetch(0)
  raise unless method.body.body.one? && tail.name==:each && tail.receiver.name==method.parameters.rest.name
  raise if tail.breadth_first_search{|n|Prism::BreakNode===n || Prism::ReturnNode===n}
  deps=%w[queue_current_only no_external_entries stable_dispatch global_id_same_family no_ivar_replacement]+edges.map(&:last)
  lost=deps & held
  sig="sig/sigfactory/#{name}.rbs"
  text=File.read(File.join(root,sig))
  edits=[]
  if lost.empty?
    raise unless text.sub!(/def perform: \(\*untyped (\w+)\) (.*) -> untyped$/){"def perform: (*::#{model} #{$1}) #{$2} -> ::Array[::#{model}]"}
    edits=%w[argument return]
    if !(held & %w[no_rest_mutation standard_each]).empty?
      text.sub!(/(def perform: .* -> )::Array\[::#{model}\]$/){$1+"untyped"} or raise
      edits.pop
    end
  end
  RBS::Parser.parse_signature(text)
  File.write(File.join(out,name+".rbs"),text)
  ledger<<{job:,sites:,model:,edges:,deps:,lost:,return_deps:%w[no_rest_mutation standard_each],edits:,sig_digest:Digest::SHA256.file(File.join(root,sig)).hexdigest}
end
File.write(out+".json",JSON.generate({ledger:,held:,digests:,report:Digest::SHA256.file(report).hexdigest,verified:false,rename:false}))
p ledger.map{|row|row[:edits].size}
