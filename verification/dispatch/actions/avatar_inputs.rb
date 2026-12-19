require_relative "cache_store_paths"
root,prior,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(prior+"-methods.json"))
table=data["methods"].to_h { [_1["key"],_1] }
sites=Hash.new { |h,k| h[k]=[] }
Dir.glob("{app,lib,config}/**/*.{rb,erb}",base:root).sort.each do |path|
  text=File.read("#{root}/#{path}")
  next unless text.match?(/\bavatar_(img|path|url)\b/)
  sha=Digest::SHA256.hexdigest(text)
  if path.end_with?(".erb")
    raise unless text.scan(/\bavatar_(?:img|path|url)\b/).size==1 && text.include?("<%= avatar_img(@showing_user, 100) %>")
    sites["avatar_img"] << [path,sha,text.lines.index { _1.include?("avatar_img(") }+1,"100"]
    next
  end
  tree=Prism.parse(text)
  raise unless tree.success?
  AssociationGuard.nodes(tree.value,Prism::CallNode).each do |call|
    name=call.name.to_s
    next unless %w[avatar_img avatar_path avatar_url].include?(name)
    args=call.arguments&.arguments || []
    raise if call.block || args.any? { Prism::SplatNode===_1 }
    if name=="avatar_img"
      raise unless args.size==2 && Prism::IntegerNode===args.last
    else
      raise unless args.size<=1
    end
    sites[name] << [path,sha,call.location.start_line,args.last&.slice || "default"]
  end
end
helper=File.read("#{root}/app/helpers/application_helper.rb")
fn=AssociationGuard.nodes(Prism.parse(helper).value,Prism::DefNode).find { _1.name==:avatar_img }
raise unless fn.parameters.slice=="user, size" && fn.body.body.size==1 && fn.body.body.first.name==:image_tag
ids=["avatar_img:entries","integer_literals"]
changes=[]
plans=[]
sites.each do |name,entries|
  deps=[]
  owner=name=="avatar_img" ? "::ApplicationHelper" : "::User"
  key=[owner,false,name]
  unless name=="avatar_img"
    model=Prism.parse(File.read("#{root}/app/models/user.rb")).value
    defn=AssociationGuard.nodes(model,Prism::DefNode).find { _1.name.to_s==name }
    raise unless defn.parameters.slice=="size = 100"
    deps=[name+":entries",name+":default"]
    entries.each do |path,sha,line,value|
      next if value=="default" || value.match?(/\A\d+\z/)
      raise unless path=="app/helpers/application_helper.rb" && line.between?(fn.location.start_line,fn.location.end_line) && ["size","size * 2"].include?(value)
      deps+=ids+["Integer#*","stable size"]
    end
  else
    deps=ids
  end
  plans << {change:[key,"size","::Integer"],entries:,ids:deps.uniq}
end
plans << {change:[["::ApplicationHelper",false,"avatar_img"],nil,"::String"],ids:["ActionView#image_tag"],entries:[fn.body.slice]}
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,boot:data["boot"],verified:false,rename:false,
 assumptions:["reviewed literal template, indexed direct calls only; no external, reflective or alternate host entry, stable size, standard integer multiplication and image_tag returns String subtype"]}))
p changes,sites.transform_values(&:size)
