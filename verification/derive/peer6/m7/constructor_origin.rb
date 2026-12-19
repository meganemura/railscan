require_relative "forward_catalog"
lib,proofs,facts,root,core,out=ARGV
pin("#{lib}/sigfactory/signatures.rb","3c9c75c18bf046ce7eedd75648d26d5b86f508f9312002934fdf7256e7ed15b9")
pin("#{lib}/sigfactory/facts.rb","233d56dd49055a2df61782398a56d22e51e9a3a812a1b93bd894e55649b9fdb2")
require File.expand_path("#{lib}/sigfactory/signatures.rb")
table=Sigfactory::Signatures.method(:singular_table)
raise unless table.source_location.first==File.expand_path("#{lib}/sigfactory/signatures.rb")
raw=JSON.parse(pin(proofs,"cbd34df8df1020254170121538b8b52acc599a278a8ac55b9f98e03a1bc22e56"))[117,117]
models=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("models").to_h{|m|[m["name"],m]}
b,map=builder(root)
rows=raw.map do |r|
  owner,role,method,label=r.values_at("owner","role","method","label")
  model=models.fetch(owner)
  a=model["associations"].find{|x|x["name"]==role && !x["collection"]}
  # This experiment supplies the missing flag. It is not a format 69 boot.
  poly=r.fetch("source")!="plain"
  assoc=Sigfactory::Facts::Association.new(**{inverse_of:nil}.merge(a.transform_keys(&:to_sym)).merge(polymorphic:poly))
  names=table.call(assoc).map{|pattern,_|format(pattern,role)}
  builder=model.fetch("generated_methods").any?{|m|m["name"]=="build_"+role && m["singleton"]==false &&
    m["visibility"]=="public" && m["parameters"]==[["rest","params"]]}
  present=b.build_instance(map.fetch("::"+owner)).methods[label.to_sym]&.accessibility==:public
  raise unless present==r["present"]
  {owner:owner,role:role,label:label,row:{source:r["source"],method:method,present:present},
   poly:poly,table:names.include?(label),delegatedBuilder:builder}
end
bad=rows.flat_map{|r|[r.merge(table:!r[:table]),r.merge(poly:!r[:poly]),r.merge(delegatedBuilder:!r[:delegatedBuilder])]}
Dir.mkdir(out)
file="#{out}/rows.json"
File.write(file,JSON.generate(rows+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>core},"lean","--run","#{__dir__}/ConstructorOrigin.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*rows.size+[false]*bad.size
p [rows.size,rows.count{|r|r[:table]},rows.count{|r|r[:row][:present]},bad.size]
