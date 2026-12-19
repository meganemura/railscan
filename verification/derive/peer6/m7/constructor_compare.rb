require_relative "forward_catalog"
proofs,mode,facts,root,out=ARGV
rows=JSON.parse(pin(proofs,"cbd34df8df1020254170121538b8b52acc599a278a8ac55b9f98e03a1bc22e56"))[117,117]
def reflections(f)
  raise ArgumentError,"need facts 69" unless f.fetch("sigfactory")==69
  result={}
  f.fetch("models").each do |m|
    m.fetch("associations").each do |a|
      next if a.fetch("collection")
      key=[m.fetch("name"),a.fetch("name")]
      flag=a.fetch("polymorphic")
      raise ArgumentError,key.inspect if result.key?(key) || ![true,false].include?(flag)
      result[key]=[a.fetch("macro"),flag]
    end
  end
  result
end
want=rows.to_h do |r|
  macro=%w[belongs_to delegated_type].include?(r["proof"]["macro"]) ? "belongs_to" : "has_one"
  [r.values_at("owner","role"),[macro,r["source"]!="plain"]]
end
raise unless want.size==39
f=JSON.load_file(facts)
if mode=="simulation"
  raise unless f.fetch("sigfactory")==67
  f["sigfactory"]=69
  f["models"].each do |m|
    m["associations"].each do |a|
      next if a["collection"]
      a["polymorphic"]=want.fetch([m["name"],a["name"]]).last
    end
  end
  raise unless reflections(f)==want
  f["models"].each do |m|
    m["associations"].each do |a|
      next if a["collection"]
      value=a.fetch("polymorphic")
      a["polymorphic"]=!value
      raise if reflections(f)==want
      a["polymorphic"]=nil
      begin
        reflections(f)
        raise "accepted null"
      rescue ArgumentError
        a["polymorphic"]=value
      end
    end
  end
elsif mode!="returned"
  raise "choose simulation or returned"
end
raise "different association inventory or reflection" unless reflections(f)==want
b,map=builder(root)
actual=rows.map do |r|
  d=b.build_instance(map.fetch("::"+r.fetch("owner")))
  hit=d.methods[r.fetch("label").to_sym]
  raise "hidden method" if hit && hit.accessibility!=:public
  r.merge("present"=>!!hit,"origin"=>hit&.defined_in&.to_s,"types"=>hit&.method_types&.map(&:to_s))
end
Dir.mkdir(out)
path="#{out}/rows.json"
File.write(path,JSON.generate(actual))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ConstructorSet.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
flags=JSON.parse(log.lines.last)
changed=rows.zip(actual).select{|r,a|r!=a}
files=Dir.glob("#{root}/sig/**/*.rbs").sort.to_h{|file|[file.delete_prefix(root+"/"),Digest::SHA256.file(file).hexdigest]}
File.write("#{out}/report.json",JSON.generate({mode:mode,input:Digest::SHA256.file(facts).hexdigest,
  files:files,flags:flags,changed:changed}))
p [mode,flags.count(true),changed.size]
raise unless flags==[true]*117
