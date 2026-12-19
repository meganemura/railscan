require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
proof=JSON.parse(File.read(out+".json"))
raise unless proof["edges"].size==8
%w[callback params tests].each do |dep|
  root=out+"-"+dep
  proof["rules"].each do |name,(key,type,deps)|
    path="/oauth/"+name+".rbs"
    text=File.read(root+path)
    if dep=="tests" || deps.include?(dep)
      raise unless text==File.read(base+path)
    else
      raise unless text==File.read(out+path) && text.include?(key.sub("untyped",type))
    end
  end
end
