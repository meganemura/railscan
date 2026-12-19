require "prism"
require "digest"
require "json"
require "open3"
out=ARGV.fetch(0)
queries=[]
sites=[]
%w[activesupport activerecord simplecov parser].each do |gem|
  spec=Gem::Specification.find_by_name(gem)
  root=spec.full_gem_path
  Dir.glob("#{root}/lib/**/*.rb").sort.each do |path|
    src=File.binread(path)
    next unless src.include?("define_method") || src.include?("alias_method")
    parsed=Prism.parse(src)
    next unless parsed.success?
    nodes=[parsed.value]
    nodes.each{|n|nodes.concat(n.compact_child_nodes)}
    targets=nodes.grep(Prism::DefNode).map{|n|n.name.to_s}.uniq
    nodes.grep(Prism::CallNode).each do |n|
      next unless %i[define_method alias_method].include?(n.name)
      arg=n.arguments&.arguments&.first
      next unless Prism::InterpolatedStringNode===arg || Prism::InterpolatedSymbolNode===arg
      parts=arg.parts
      next unless parts.any?{|p| Prism::EmbeddedStatementsNode===p || Prism::EmbeddedVariableNode===p}
      left,right=[parts.first,parts.last].map{|x|Prism::StringNode===x ? x.unescaped.b : "".b}
      next unless left.ascii_only? && right.ascii_only?
      sites<<[spec.full_name,path.delete_prefix(root+"/"),Digest::SHA256.hexdigest(src),n.location.start_line,left,right,targets]
      targets.each{|t|queries<<{left:left.bytes,right:right.bytes,target:t.bytes}}
    end
  end
end
file="#{out}/names.json"
File.write(file,JSON.generate(queries))
File.write("#{out}/sites.json",JSON.generate(sites))
log,status=Open3.capture2e("lean","--run","#{__dir__}/NameCheck.lean",file)
raise log unless status.success?
answers=JSON.parse(log.lines.last)
raise unless answers==queries.map{|q|
  l,r,t=q.values_at(:left,:right,:target).map{|bytes|bytes.pack("C*")}
  t.start_with?(l) && t.end_with?(r) && t.bytesize>=l.bytesize+r.bytesize
}
File.write("#{out}/possible.json",JSON.generate(answers))
p [sites.size,answers.tally]
