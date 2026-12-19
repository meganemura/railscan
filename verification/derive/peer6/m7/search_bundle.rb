require "json"
require "digest"
require "rbs"
require "prism"
require "active_record"
require "active_support/time"
require "parslet"
require "open3"
dir=ARGV.fetch(0)
app="verification/targets/lobsters"
lock=File.read("#{app}/Gemfile.lock")
files=%w[roots20 attributes search].map{|n|File.read("#{dir}/#{n}.rbs")}
def ids(src,expected=57)
  pairs=RBS::Parser.parse_signature(src).last.flat_map do |d|
    d.members.map do |m|
      raise unless m.kind==:instance && !m.visibility
      [[d.name.to_s,m.name.to_s],m.overloads.map{|o|o.method_type.to_s}]
    end
  end
  raise unless pairs.size==expected && pairs.to_h.size==expected
  pairs.to_h
end
src=files.join
before=ids(src)
inventory=JSON.load_file("#{dir}/lobsters.json")
providers=[]
%w[CommentVoteHydrator Hat ModMail User].each do |name|
  hits=inventory.filter_map do |path,sha,_|
    file="#{app}/#{path}"
    raise unless Digest::SHA256.file(file).hexdigest==sha
    cls=Prism.parse_file(file).value.statements.body.grep(Prism::ClassNode).find{|n|n.constant_path.slice==name}
    [path,cls.location.start_line,sha] if cls
  end
  raise name unless hits.one?
  providers<<{name:"::#{name}",deps:[],origin:hits.first.first,kind:"class",witness:hits.first}
end
%w[ActiveRecord::Relation ActiveSupport::Duration ActiveSupport::TimeWithZone Parslet::Slice ActiveRecord ActiveSupport Parslet].each do |name|
  obj=Object.const_get(name)
  raise unless Module===obj && obj.name==name
  file,line=Object.const_source_location(name)
  gemname=name.split("::").first.downcase
  if gemname=="parslet"
    root=File.expand_path("#{dir}/pkg/parslet-2.0.0")
    version="2.0.0"
  else
    spec=Gem.loaded_specs.fetch(gemname)
    root=spec.full_gem_path
    version=spec.version.to_s
  end
  raise name unless file.start_with?("#{root}/") && lock.lines.include?("    #{gemname} (#{version})\n")
  providers<<{name:"::#{name}",deps:name.include?("::") ? ["::#{name.split("::").first}"] : [],
    origin:"#{gemname}-#{version}",kind:Class===obj ? "class" : "module",
    witness:[file.delete_prefix("#{root}/"),line,Digest::SHA256.file(file).hexdigest]}
end
path="#{dir}/search_names.json"
File.write(path,JSON.pretty_generate(providers))
def names(path,*cut)
  text,status=Open3.capture2("lean","--run","verification/derive/NameClosure.lean",path,*cut)
  raise text unless status.success?
  JSON.parse(text.lines.last)
end
live=names(path)
raise unless live.sort==providers.map{|r|r[:name]}.sort
lost=live-names(path,"parslet-2.0.0")
raise unless lost.sort==%w[::Parslet ::Parslet::Slice]
headers=providers.reverse.map{|r|"#{r[:kind]} #{r[:name]}\nend\n"}.join
raise unless ids(headers+src)==before
File.write("#{dir}/search_bundle.rbs",headers+src)
p [before.size,providers.size,lost]
def decode(entries)
  entries.map{|(owner,name),sigs|{owner:owner,name:name,signatures:sigs}}
end
parts=files.zip([30,22,5]).map{|s,n|decode(ids(s,n))}
output=decode(ids(File.read("#{dir}/search_bundle.rbs")))
File.write("#{dir}/bundle.json",JSON.generate({parts:,output:}))
