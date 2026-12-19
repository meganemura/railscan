require "json"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
abort unless system(RbConfig.ruby,File.join(__dir__,"finder259.rb"),root)
load File.join(__dir__,"route262.rb")
routes=JSON.parse(File.read("#{root}/route262.json"))
fx=JSON.parse(File.read("#{root}/finder259.json"))
abort unless routes["pins"]==fx["pins"]
proof=[]
{"story_finder"=>["Story","::Story?"],"comments_controller"=>["Comment","(::Comment | nil)"]}.each do |file,(model,original)|
  owners=routes["out"].select{|r|r["model"]==model}
  abort unless owners.size==(model=="Story" ? 3 : 1)
  missing=owners.reject do |r|
    by_route=r["result"]=="::#{model}?" && !held.include?("other_entries")
    by_effect=!held.include?("effects") && fx.fetch("rows").any?{|x|x["host"]==r["host"] && x["result"]=="::#{model}?"}
    by_route || by_effect
  end
  base=File.read("tmp/pre266-#{file}.rbs")
  old="def find_#{model.downcase}: () ?{ (?) -> untyped } -> #{original}"
  abort unless base.scan(old).one?
  type=if owners.any?{|r|r["result"]=="untyped"}
    "untyped"
  elsif missing.empty?
    original
  else
    "(::#{model} | ::Array[::#{model}] | nil)"
  end
  base.sub!(old,old.delete_suffix(original)+type)
  File.write("#{root}/sig/sigfactory/#{file}.rbs",base)
  proof<<{model:,held:,missing:missing.map{|r|r["host"]},type:}
end
File.write("#{root}/widen266.json",JSON.pretty_generate(proof))
