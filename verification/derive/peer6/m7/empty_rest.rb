require "json"
require "fileutils"
require "digest"
require "rbs"
base,out,rails=ARGV
def pin(path,sha)
  raw=File.read(path)
  raise path unless Digest::SHA256.hexdigest(raw)==sha
  raw
end
pins={"actionpack/lib/abstract_controller/helpers.rb"=>"b502f60df54660a6f2097dfe082483b439dec5673e54461f2d01b2fc5b7ccdc0",
      "activesupport/lib/active_support/delegation.rb"=>"e3fa82eb32a5036010954e5ed915cf74490d9118bea78e36a7a8a56d5cc054db"}
pins.each{|path,sha|pin("#{rails}/#{path}",sha)}
rows=JSON.parse(pin("#{base}/decoded.json","7a5874f2aa7c2a357eb1d028fe04e0e7a7495c665aee65bcdbbcd2d53999b6a7"))
expected,actual=JSON.parse(pin("#{base}/certificate.json","1e3293d6f356ac3191c77f232c7648f0218eb9ca3537d87b5b90bb3ee08718bf"))
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
rules={}
[94,97,100,103,519,362,786,811,861].each do |id|
  r=rows.fetch(id-2)
  path=r["path"]
  key=r.fetch("key").take(3)
  entry=expected.find{|e|JSON.parse(e["key"])==[path,*key]}
  raise unless entry["branches"].one?
  old=entry["branches"].first
  raise unless old.start_with?("(*untyped, **untyped)")
  fresh=old.sub("(*untyped, **untyped)","(*bot, **bot)")
  file="#{out}/sig/#{path}"
  src=File.read(file)
  anchor="  def #{key.last}: "
  raise path unless src.lines.count(anchor+old+"\n")==1
  File.write(file,src.sub(anchor+old){anchor+fresh})
  entry["branches"]=[fresh]
  decl=RBS::Parser.parse_signature(File.read(file)).last.select{|c|[key.first,key.first+"::_Record"].include?(c.name.to_s)}
  hits=decl.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select{|m|m.name.to_s==key.last && m.kind==:instance}
  raise unless hits.one? && hits.first.overloads.one?
  mt=hits.first.overloads.first.method_type
  actual.find{|e|e["key"]==entry["key"]}["branches"]=[mt.to_s]
  %w[* **].each_with_index do |label,j|
    i=id-2+j
    slot=rows.fetch(i-2)
    raise unless slot["key"]==key+[label] && slot["type"]=="untyped"
    slot.merge!("type"=>"bot","decoded"=>"bot","status"=>"empty_normal_domain")
    rules[i]=["bot",id]
  end
end
raise unless actual==expected
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
File.write("#{out}/certificate.json",JSON.generate([expected,actual]))
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,rails:pins,credit:false,requires:[
 "normal forwarding only, target set complete, no allow_nil bypass, argument lists unchanged after binding",
 "exact Ruby dispatch and macro expansion; does not classify calls that raise"]}))
puts Digest::SHA256.file("#{out}/decoded.json").hexdigest
