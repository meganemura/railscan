require_relative "cache_store_paths"
root,prior,facts,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(prior+"-methods.json"))
raise unless data["boot"]==Digest::SHA256.file(facts).hexdigest
models=JSON.parse(File.read(facts))["models"]
table=data["methods"].to_h { [_1["key"],_1] }
plans=[]
predicates=[]
models.each do |m|
  path=m["path"]
  next unless path&.start_with?("app/models/") && File.file?("#{root}/#{path}")
  text=File.read("#{root}/#{path}")
  next unless text.include?("typed_store") || text.include?(".helpers.image_")
  tree=Prism.parse(text)
  raise unless tree.success?
  cl=tree.value.statements.body.grep(Prism::ClassNode).find { _1.constant_path.slice==m["name"] }
  next unless cl
  owner="::"+m["name"]
  file=path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
  next unless data["signatures"][file]
  sig=File.read("#{prior}/#{file}")
  proof={path:,sha:Digest::SHA256.hexdigest(text),owner:,file:}
  cl.body.body.each do |node|
    if Prism::DefNode===node && !node.receiver
      key=[owner,false,node.name.to_s]
      next unless table.dig(key,"result")==false && Prism::StatementsNode===node.body && node.body.body.size==1
      call=node.body.body.first
      next unless Prism::CallNode===call && call.receiver&.slice=="ActionController::Base.helpers" && [:image_path,:image_url].include?(call.name)
      args=call.arguments.arguments
      next unless args.size==2 && Prism::InterpolatedStringNode===args.first && args.last.slice=="skip_pipeline: true"
      plans << proof.merge(change:[key,nil,"::String"],call:call.slice,line:call.location.start_line,ids:["ActionController::Base.helpers","ActionView::Helpers::AssetUrlHelper##{call.name}","asset_path"])
    elsif Prism::CallNode===node && node.name==:typed_store && !node.receiver && node.arguments.arguments.size==1 && Prism::BlockNode===node.block
      var=node.block.parameters.slice[/\A\|(\w+)\|\z/,1]
      next unless var
      node.block.body.body.each do |field|
        next unless Prism::CallNode===field && field.receiver&.slice==var && field.name==:boolean
        next unless field.arguments.slice.match?(/\A:\w+, default: (true|false)\z/)
        name=field.arguments.arguments.first.unescaped
        next unless m["accessors"].include?(name) && !sig.include?("def #{name}?:")
        next if cl.body.body.any? { Prism::DefNode===_1 && _1.name.to_s==name+"?" }
        predicates << proof.merge(name:,line:field.location.start_line,ids:["store generation",owner+"#"+name+"?"])
      end
    end
  end
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
active=predicates.reject { _1[:ids].include?(ENV["REVOKE"]) }
active.group_by { _1[:file] }.each do |file,rows|
  sig=File.read("#{out}/#{file}")
  owner=rows.first[:owner]
  mod=owner+"::GeneratedAttributeMethods"
  unless sig.include?("include #{mod}")
    raise if sig.include?(mod)
    raise unless sig.sub!(/^class #{Regexp.escape(owner)} < .*$/) { |line| line+"\n  include #{mod}" }
    sig << "\nmodule #{mod}\nend\n"
  end
  raise unless sig.sub!(/^module #{Regexp.escape(mod)}$/) { |line| ([line]+rows.map { "  def #{_1[:name]}?: () -> bool" }).join("\n") }
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/#{file}",sig)
  data["signatures"][file]=Digest::SHA256.hexdigest(sig)
end
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,predicates:,active:,changes:,boot:data["boot"],verified:false,rename:false,
  assumptions:["normal Rails asset helpers return String for interpolated String on normal exit","ordinary lazy predicate generation, no collision or overrides; revalidate class identity, owner, lookup and source after reload"]}))
p changes,active.map { _1[:name] }
