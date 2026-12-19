# Reviewed source slice. Neither the probe nor the source hash proves a
# closed world. The output references the additional HTML4 document axiom.
require "json"
require "prism"
require "digest"
require "rbs"
root,rbs,out=ARGV
raise if File.exist?(out)
sha=->(path){Digest::SHA256.file(path).hexdigest}
file="app/models/story.rb"
raise unless sha[root+"/"+file]=="5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa"
archive="25865ccb462f714e712fdf8906fde07849cb6704a808e3d629d75baa5af5dd3b"
raise unless File.read(root+"/Gemfile.lock").include?("nokogiri (1.19.7-x86_64-linux-gnu) sha256="+archive)
names=%w[canonical_target valid_canonical_uri?]
direct=[]
computed=[]
inputs=Dir.glob("{app,lib}/**/*.rb",base:root).sort.to_h do |path|
  tree=Prism.parse_file(root+"/"+path)
  raise path unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n
      if names.include?(n.name.to_s)
        raise if n.receiver || !n.arguments.arguments.one?
        direct<<[path,n.location.start_line,n.name.to_s,n.arguments.arguments.first.slice]
      elsif path==file && n.name==:send
        raise if n.receiver || !n.arguments.arguments.one?
        arg=n.arguments.arguments.first
        raise unless Prism::LocalVariableReadNode===arg || Prism::CallNode===arg
        computed<<[n.location.start_line,arg.slice]
      end
    elsif (Prism::SymbolNode===n || Prism::StringNode===n) && names.include?(n.unescaped)
      raise "reflective name"
    end
    false
  end
  [path,sha[root+"/"+path]]
end
raise unless direct.sort==[[file,1237,names.first,"parsed"],[file,1238,names.last,"cu"]]
raise unless computed.sort==[[493,"k"],[496,"k.values.first"]]
entry=%w[private_req no_other_entries ordinary_send stable_owners]
doc=%w[html4_parse]
text=%w[css_element_or_nil attribute_or_nil ordinary_nil attr_text_string]
plans=[
 [names.first,"parsed","::Nokogiri::HTML4::Document",entry+doc],
 [names.first,nil,"::String",entry+doc+text],
 [names.last,"url","::String",entry+doc+text+["normal_only"]],
 [names.last,nil,"(false | ::Integer | nil)",%w[stable_owners string_match_index ordinary_to_s]]]
hold=ENV["HOLD"].to_s.split(",")
s=File.read(rbs)
evidence=plans.map do |name,param,type,deps|
  lines=s.lines.select{|l|l.start_with?("  private def "+name+": ")}
  raise unless lines.one?
  before=lines.first
  after=param ? before.sub("(untyped "+param+")","("+type+" "+param+")") : before.sub(/ -> untyped$/, " -> "+type)
  raise if before==after
  lost=deps & hold
  s.sub!(before,after) if lost.empty?
  {name:,param:,type:,deps:,lost:}
end
RBS::Parser.parse_signature(s)
File.write(out,s)
File.write(out+".json",JSON.generate({archive:,inputs:,rbs:sha[rbs],direct:,computed:,evidence:,verified:false,rename:false,
  unresolved:["requires HTML4::Document declaration","external reflection","unreviewed per-object overrides"]}))
p evidence.count{|x|x[:lost].empty?}
