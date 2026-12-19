require_relative "forward_catalog"
base,out=ARGV
shape={"kw"=>"(**bot)",nil=>"()"}.fetch(ARGV[2])
a,b=JSON.parse(pin("#{base}/certificate.json","e09c61b4f031c9e8bd0ae2784cde00e66720a4f35fb03c992115c4073ab8e395"))
raise unless a==b
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
delta=[]
pat="(*bot, **bot)"
files={}
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  src=File.read(path)
  next unless src.include?(pat)
  file=path.delete_prefix(out+"/sig/")
  before=RBS::Parser.parse_signature(src).last
  replaced=src.gsub(pat,shape)
  File.write(path,replaced)
  after=files[file]=RBS::Parser.parse_signature(File.read(path)).last
  start=delta.size
  before.zip(after).each do |x,y|
    next unless x.respond_to?(:members)
    x.members.zip(y.members).each do |m,n|
      next unless RBS::AST::Members::MethodDefinition===m && branches(m).any?{|s|s.start_with?(pat)}
      raise unless m.kind==:instance && n.name==m.name && m.overloads.one? && n.overloads.one?
      raise unless branches(n)==[branches(m).first.sub(pat,shape)]
      delta<<{file:,owner:x.name.to_s,name:m.name.to_s,before:branches(m).first,after:branches(n).first}
    end
  end
  raise unless src.scan(pat).size==delta.size-start
end
raise unless delta.size==219
changes=a.select{|x|x["branches"].any?{|s|s.start_with?(pat)}}
raise unless changes.size==9
changes.each{|x|x["branches"].map!{|s|s.sub(pat,shape)}}
b.each do |x|
  file,owner,side,name=JSON.parse(x["key"])
  next unless files.key?(file)
  candidates=files[file].select{|d|d.respond_to?(:members) && [owner,owner+"::_Record"].include?(d.name.to_s)}
  matches=candidates.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select{|m|m.name.to_s==name && m.kind==(side=="true" ? :singleton : :instance)}
  raise unless matches.one?
  x["branches"]=branches(matches.first)
end
raise unless a==b
File.write("#{out}/certificate.json",JSON.generate([a,b]))
File.write("#{out}/delta.json",JSON.generate(delta))
p delta.map{|r|r[:name]}.tally
