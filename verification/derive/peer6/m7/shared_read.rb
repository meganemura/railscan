require "rbs"
require "json"
require "open3"
root,out=ARGV
def tags(t)
  return t.types.flat_map{|a|tags(a)}.uniq.sort if t.is_a?(RBS::Types::Union)
  raise if t.to_s.include?("untyped")
  [t.to_s]
end
cells=[["page","::Page","preview_renderer"],["action_text/markdown","::ActionText::Markdown","renderer"],
       ["oauth/client_metadata_document","::Oauth::ClientMetadataDocument","http"]].map do |path,owner,name|
  ds=RBS::Parser.parse_signature(File.read("#{root}/sig/#{path}.rbs")).last.select{|d|d.name.to_s==owner}
  raise unless ds.one?
  methods=ds.first.members.grep(RBS::AST::Members::MethodDefinition)
  cell={}
  {instance: :instance,class: :singleton}.each do |label,kind|
    r,w=[name,name+"="].map do |n|
      ms=methods.select{|m|m.name.to_s==n && m.kind==kind}
      raise unless ms.one? && ms.first.overloads.one?
      ms.first.overloads.first.method_type.type
    end
    raise unless w.required_positionals.one? && tags(w.required_positionals.first.type)==tags(w.return_type)
    cell["#{label}Read"]=tags(r.return_type)
    cell["#{label}Write"]=tags(w.return_type)
  end
  cell
end
bad=cells.flat_map do |c|
  %w[instanceRead classRead].map{|key|c.merge(key=>c.fetch(key)-[c["instanceWrite"].first])}
end
File.write(out,JSON.pretty_generate(cells+bad),mode:"wx")
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"SharedWriter.lean"),out)
puts log
raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*3+[false]*6
