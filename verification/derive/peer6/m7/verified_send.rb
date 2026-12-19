require_relative "mint_replay"
require "open3"
source,root,out=ARGV
matches=JSON.parse(pin(source,"7ecd65a099c1a41b61630b6c45dabc45dfc30a68d039e0e6607dfd03553a6ef3"))
pins=DATA.readlines.to_h{|l|sha,name=l.split;[name,sha]}
decls=pins.to_h do |name,sha|
  text=pin("#{root}/#{name.downcase}.rbs",sha)
  owners=RBS::Parser.parse_signature(text).last.select{|d|d.name.to_s=="::#{name}"}
  raise unless owners.one?
  [name,owners.first]
end
def tag(decl,name,visibility=nil)
  methods=decl.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.name.to_s==name && m.kind==:instance}
  raise name unless methods.one?
  m=methods.first
  raise name unless m.visibility==visibility && !m.overloading? && m.overloads.one?
  f=m.overloads.first.method_type.type
  raise name unless f.required_positionals.empty? && f.required_keywords.empty?
  {"::String"=>"text","::String?"=>"maybeText","::Integer"=>"integer","::Integer?"=>"maybeInteger"}.fetch(f.return_type.to_s)
end
outputs=[%w[Leafable searchable_content],%w[Leafable text_preview],%w[Leafable word_count],
         %w[Page fingerprintable_content],%w[Page word_count],%w[Section searchable_content]]
contracts={
  ["Page","markable"]=>["receiver",tag(decls.fetch("Page"),"markable"),774],
  ["Page","markdown_source"]=>["receiver",tag(decls.fetch("Page"),"markdown_source",:private),775],
  ["Section","body"]=>["receiver",tag(decls.fetch("Section"),"body"),"schema"],
  ["Page","split"]=>["text","texts","String#split()"],
  ["Page","size"]=>["texts","integer","Array#size()"]
}
rows=outputs.zip(matches).map do |(owner,name),r|
  x=r.fetch("src")
  edges=[]
  while Hash===x && x.key?("message")
    m=x.fetch("message")
    site=m.fetch("site")
    input,output,rule=contracts.fetch([owner,site.split(":").fetch(3)])
    edges<<{site:site,input:input,output:output,rule:rule}
    x=m.fetch("receiver")
  end
  r.merge(edges:edges,target:tag(decls.fetch(owner),name),method:[owner,name])
end
bad=Marshal.load(Marshal.dump([rows[0],rows[3],rows[4],rows[5],rows[2]]))
bad[0][:target]="text"
bad[1][:edges]<<bad[1][:edges].first
bad[2][:edges].delete_at(1)
bad[3][:target]="text"
bad[4]["src"]={"truth"=>{"value"=>true}}
Dir.mkdir(out)
path="#{out}/inputs.json"
File.write(path,JSON.pretty_generate(rows+bad))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"VerifiedSend.lean"),path)
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*6+[false]*5
puts log
__END__
44be886dfc79d265e1e84acdcff1d0397b10a176d74a03639a9a4b1b171d44c3 Leafable
bf3477f9cb719729f30ee14bfb5c5078588ad0342c34942f6b0f33ba9533ea65 Page
f5462db159b85cc78346c64ac4ffaa7038c26dcfcca799043f9ee26ebfc74b94 Section
