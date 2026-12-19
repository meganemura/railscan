require "sigfactory"
require "sigfactory/scarp_project"
require "digest"
require "rbs"
include Sigfactory
root,out=ARGV
raise if File.identical?(root,out)
report=JSON.parse(File.read("#{out}/broad.proof.json"))
raise unless report["proof"].values.all?{|x|x["active"]}
pins=report["pins"].merge(
 "models/story"=>"5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa",
 "models/topic"=>"2c664eb979c4504c41715916a5f59197799bea4d43180c5dd4e4090bd8055a79",
 "models/user"=>"16190541aabeb5878a858240f672916995dc608d4d88dc4f23b75420e009c304")
pins.each{|file,h|raise unless Digest::SHA256.file("#{root}/app/#{file}.rb").hexdigest==h}
files=JSON.parse(File.read("#{root}/base.json"))["files"].select{|f|f["kind"]=="ruby"}
calls=files.flat_map{|f|ScarpProject.calls_from(f)}.select{|c|c.name=="paginate"}
raise unless calls.size==14
held=ENV.fetch("HOLD","").split(",")
audit={}
{"Stories"=>"Story","Topics"=>"Topic"}.each do |owner,model|
  file="#{owner.downcase}_controller"
  path="sig/sigfactory/#{file}.rbs"
  plan=report["proof"].fetch(file)
  lines=plan["edges"].map{|_,line,*|line+1}
  lines<<70 if model=="Story" # Separate entry, no cache.
  edges=calls.select{|c|c.path=="app/controllers/#{file}.rb"}
  raise unless edges.map(&:line).sort==lines.sort
  rel="::#{model}::ActiveRecord_Relation"
  edges.each do |c|
    arg=model=="Story" && c.line==145 ? "untyped" : rel
    raise unless c.reached==["::#{owner}Controller#paginate"] && c.arguments==[["send",arg]] &&
      !c.receiver && !c.spread && c.keywords.empty?
  end
  # Topic argument was typed already. Keep its original signature on withdrawal.
  data=File.read("#{root}/#{path}").sub("(?untyped opts)",plan.fetch("to"))
  needs=%W[#{model}_scope ar_chain array per_page lookup paginate_entries]
  needs<<"upvoted_association" if model=="Story"
  tuple="[::Array[::#{model}], bool]"
  direct=(held & needs).empty?
  if direct
    data=data.sub(/private def paginate: .*$/) do |line|
      raise unless line.end_with?("-> ::Array[untyped]")
      line.sub("untyped scope","#{rel} scope").sub("::Array[untyped]",tuple)
    end
  end
  block=direct && (held & %w[block_entries block_lookup]).empty?
  cache=block && (held & %W[cache_fetch #{model}_cache_domain]).empty?
  data=data.sub(/private def get_from_cache: .*$/) do |line|
    raise unless line.end_with?('?{ (?) -> untyped } -> untyped')
    # Cache#fetch may yield key and write options, plain blocks ignore both.
    line.sub('?{ (?) -> untyped } -> untyped',"{ (?) -> #{tuple} } -> #{cache ? tuple : 'untyped'}")
  end if block
  RBS::Parser.parse_signature(data)
  temp="#{out}/#{path}.exit"
  File.write(temp,data)
  File.rename(temp,"#{out}/#{path}")
  audit[owner]={needs:,direct:,block:,cache:,tuple:,lines:,routes:%w[direct_yield hit miss_yield enoent_yield]}
end
p audit.transform_values{|v|v.values_at(:direct,:block,:cache)}
File.write("#{out}/exits.json",JSON.pretty_generate({pins:,audit:,held:,verified:false,rename:false}))
