require_relative "forward_catalog"
require "prism"
app,src,facts,sets,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
raw=JSON.parse(pin(sets,"2ad45285c94348bce072c815de1e5bae26ca44b4d40033f87e304b23dde34808"))
files={}
read=lambda do |path|
  root=path.start_with?("activestorage/") ? src : app
  text=File.binread("#{root}/#{path}")
  files[path]=Digest::SHA256.hexdigest(text)
  text
end
def calls(text)
  tree=Prism.parse(text)
  raise unless tree.success?
  nodes=[tree.value]
  nodes.each{|n|nodes.concat(n.compact_child_nodes)}
  nodes.grep(Prism::CallNode).reject(&:receiver)
end
def options(args)
  return {} if args.empty?
  raise unless args.one? && Prism::KeywordHashNode===args.first
  pairs=args.first.elements.map do |e|
    raise unless Prism::AssocNode===e && Prism::SymbolNode===e.key
    [e.key.unescaped,e.value.slice]
  end
  raise unless pairs.to_h.size==pairs.size
  pairs.to_h
end
raise unless read.call("activestorage/lib/active_storage/attached/model.rb").include?('has_one :"#{name}_attachment"')
raise unless read.call("lib/rails_ext/action_text_has_markdown.rb").include?('has_one :"markdown_#{name}"')
evidence={}
f["models"].each do |model|
  model["associations"].reject{|a|a["collection"]}.each do |a|
    owner=model["name"]
    role=a["name"]
    path=model["path"]
    original=read.call(path)
    name=role
    macro=a["macro"]
    case role
    when "leafable"
      macro="delegated_type"
    when "markdown_body"
      macro="has_markdown"
      name="body"
    when /_(attachment|blob)$/
      macro="has_one_attached"
      name=role.sub(/_(attachment|blob)$/,"")
      if owner=="ActiveStorage::Blob"
        raise unless original.include?("include Representable")
        path="activestorage/app/models/active_storage/blob/representable.rb"
      end
    when "leaf","book","edit"
      if %w[Page Section Picture].include?(owner)
        raise unless original.include?("include Leafable")
        path="app/models/leafable.rb"
      end
    end
    hit=calls(read.call(path)).select do |n|
      next unless n.name.to_s==macro
      arg=n.arguments.arguments.first
      Prism::SymbolNode===arg && arg.unescaped==name
    end
    raise [owner,role].inspect unless hit.one?
    opts=options(hit.first.arguments.arguments.drop(1))
    raise unless [nil,"true"].include?(opts["polymorphic"])
    kind=macro=="delegated_type" ? "delegated" : opts["polymorphic"] ? "poly" : "plain"
    expected=%w[has_one has_one_attached has_markdown].include?(macro) ? "has_one" : "belongs_to"
    raise unless a["macro"]==expected
    evidence[[owner,role]]={source:kind,path:path,start:hit.first.location.start_offset,macro:macro,options:opts}
  end
end
p evidence.values.map{|e|e[:macro]}.tally
manifest=JSON.generate(files.sort.to_h)
p Digest::SHA256.hexdigest(manifest)
raise unless Digest::SHA256.hexdigest(manifest)=="96d1ff41724f8f371217fe3836c549d67249ea926a1bff0611dc292689088556"
raise unless evidence.size==39
groups=raw.first(234).each_slice(117).map do |rows|
  rows.map do |row|
    proof=evidence.fetch(row.values_at("owner","role"))
    raise unless ["unknown",proof[:source]].include?(row["source"])
    row.merge("source"=>proof[:source],"proof"=>proof)
  end
end
groups<<groups.last.map{|r|r.merge("source"=>"unknown")}
Dir.mkdir(out)
File.write("#{out}/manifest.json",manifest)
file="#{out}/proofs.json"
File.write(file,JSON.generate(groups.flatten))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ConstructorSet.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
flags=JSON.parse(log.lines.last).each_slice(117).to_a
raise unless flags.map{|a|a.count(true)}==[111,117,0]
raise unless groups.first.zip(flags.first).all?{|r,v|v==(r["source"]!="poly")}
p flags.map{|a|a.count(true)}
