require_relative "forward_catalog"
base,dir,out=ARGV
expected,read=JSON.parse(pin("#{base}/certificate.json","fad055185d94de0249c3fe18a221c7544e4aea6b71418c5dd0489bce6b12f13a"))
raise unless expected==read
scenarios=JSON.load_file("#{dir}/masks.json")
domain=scenarios.first.fetch("live")
Dir.mkdir(out)
scenarios.each_with_index do |s,i|
  dest="#{out}/#{i}"
  Dir.mkdir(dest)
  FileUtils.cp_r("#{base}/sig",dest)
  FileUtils.cp_r("#{dir}/#{i}/sig/.",dest+"/sig")
  lost=domain-s.fetch("live")
  project=expected.map do |x|
    key=JSON.parse(x.fetch("key")).drop(1).join("#")
    next x unless lost.include?(key)
    x.merge("branches"=>x.fetch("branches").map{|t|t.sub(/ -> (?:true\?|\(true \| nil\))$/," -> untyped")})
  end
  raise unless (expected-project).size==lost.size
  File.write("#{dest}/certificate.json",JSON.generate([project,project]))
end
