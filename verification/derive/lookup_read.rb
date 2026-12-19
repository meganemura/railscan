require "nokogiri"
require "rbs"
require "open3"
require_relative "bridge133"
root,path,out=ARGV
raise unless Gem.loaded_specs.fetch("nokogiri").full_name=="nokogiri-1.19.7-x86_64-linux-gnu"
row=Bridge133.inventory(root).find { _1[:slots].last[:index]==973 }
raise unless row[:node].body.slice==%q{parsed.at_css("link[rel='canonical']").attributes["href"].text}
ms=RBS::Parser.parse_signature(File.read(path)).last.select { _1.name.to_s=="::Story" }
  .flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.name==:canonical_target }
raise unless ms.one? && ms.first.kind==:instance && ms.first.visibility==:private && ms.first.overloads.one?
sig=ms.first.overloads.first.method_type
raise unless !sig.block && sig.type.param_to_s=="::Nokogiri::HTML4::Document" && sig.type.return_type.to_s=="::String"
cases=[["missingNode",""],["missingAttribute",'<link rel="canonical">']]
["","/a"].each { |t| cases << [{href:{text:t}},%Q{<link rel="canonical" href="#{t}">}] }
ds=cases.map do |page,html|
  parsed=Nokogiri::HTML(html)
  raise unless parsed.instance_of?(Nokogiri::HTML4::Document)
  begin
    text=parsed.at_css("link[rel='canonical']").attributes["href"].text
    raise unless String===text
    {page:page,text:text,failure:nil}
  rescue NoMethodError => e
    raise unless e.receiver.nil?
    {page:page,text:nil,failure:e.name.to_s}
  end
end
bad=ds.map { _1.merge(text:"wrong") }
File.write(out,JSON.generate(ds+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/LookupExit.lean",out)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*ds.size+[false]*bad.size
p [ds.size,bad.size]
