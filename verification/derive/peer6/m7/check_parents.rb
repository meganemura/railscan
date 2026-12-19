require "rbs"
require "json"
root=ARGV.fetch(0)
facts=JSON.load_file("#{root}/names.json").fetch("entries").map do |name,parent,*|
  {child:"::"+name,parent:"::"+parent}
end
def decode(text)
  ds=RBS::Parser.parse_signature(text).last
  mod=ds.shift
  raise unless mod.is_a?(RBS::AST::Declarations::Module) && mod.name.to_s=="::Minitest" && mod.members.empty?
  ds.map do |d|
    raise unless d.is_a?(RBS::AST::Declarations::Class) && d.members.empty? &&
      d.type_params.empty? && d.super_class.args.empty?
    {child:d.name.to_s,parent:d.super_class.name.to_s}
  end
end
raw=File.read("#{root}/api/external.rbs")
bad=raw.sub("::Nokogiri::XML::Attr < ::Nokogiri::XML::Node","::Nokogiri::XML::Attr < ::String")
Dir.mkdir("#{root}/wrong")
File.write("#{root}/wrong/external.rbs",bad)
File.write("#{root}/parents.json",JSON.generate([facts,[decode(raw),decode(bad)]]))
