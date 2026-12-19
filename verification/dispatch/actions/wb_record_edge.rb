require "digest"
require "json"
require "rbs"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out) || File.exist?(out+".json")
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
def image(dir)
  Dir.chdir(dir){Digest::SHA256.hexdigest(Dir["**/*.rbs"].sort.map{|p|p+"\0"+Digest::SHA256.file(p).hexdigest}.join)}
end
raise unless image(base)=="028f04c7cfeac00ff13cf76e3d84e00a894f856d3f5fde5dd39e099796079b4b"
names=File.read(root+"/app/models/leafable.rb")[/TYPES = %w\[ (.*?) \]/,1].split
raise unless names==%w[Page Section Picture]
models=JSON.parse(File.read(full+"/facts.json")).fetch("models")
targets=names.to_h do |name|
  model=models.find{|m|m["name"]==name} or raise
  matches=model.fetch("associations").select{|a|a["name"]=="markdown_body"}
  raise unless matches.map{|a|a["model"]}==(name=="Page" ? ["ActionText::Markdown"] : [])
  [name,matches.empty? ? ["nil","NoMethodError"] : ["body","ActionText::Markdown","content"]]
end
hold=ENV.fetch("HOLD","").split(",")
needs=%w[closed_entries delegated_domain pre_yield_guard model_identity forwarding]
reflect=%w[association_table stable_lookup generated_reader build_contract omitted_value]
FileUtils.cp_r(base,out)
FileUtils.cp(base+".json",out+".json")
path=out+"/action_text/tag_helper.rbs"
rbs=File.read(path)
active=!hold.intersect?(needs)
if active
  union=names.map{|s|"::"+s}.join(" | ")
  raise unless rbs.sub!("markdown_area: (untyped record","markdown_area: (("+union+") record")
  RBS::Parser.parse_signature(rbs)
  File.write(path,rbs)
end
File.write(out+".edge",JSON.pretty_generate({boot:,image:image(out),needs:,reflect:,hold:,
  candidates:active ? names : nil, branches:active && !hold.intersect?(reflect) ? targets : nil,
  unknown:"unreviewed entry, alternative builder, type outside delegated domain, lookup change",
  verified:false,rename:false}))
