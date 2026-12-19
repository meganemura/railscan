require "json"
require "digest"
app,rails,authored,out=ARGV
raise unless Digest::SHA256.file(authored).hexdigest=="c53ee69f2d1f13c5de79eb682b9c743fe63c318e32e9c031fc208ed5244de4c0"
files=JSON.load_file(authored).fetch("files")
paths=%w[actiontext/lib/action_text.rb actiontext/lib/action_text/version.rb actiontext/lib/action_text/engine.rb
 actiontext/lib/action_text/gem_version.rb actiontext/lib/action_text/deprecator.rb
 actiontext/app/helpers/action_text/tag_helper.rb railties/lib/rails/engine.rb]
lock=File.read("#{app}/Gemfile.lock")
raise unless lock.include?("revision: 439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7")
sources={}
(files.keys+paths).each do |path|
  raw=File.read(File.join(files.key?(path) ? app : rails,path))
  sha=Digest::SHA256.hexdigest(raw)
  raise path if files.key?(path) && sha!=files[path]
  sources[path]=[sha,raw.lines.map(&:strip)]
end
def line(src,i)
  s=src.fetch(i-1)
  raise if s.empty?
  s
end
events=[]
add=lambda do |kind,owner,single,field,refs|
  deps=refs.flat_map do |path,ids|
    sha,src=sources.fetch(path)
    ids.map{|i|{path:,line:i,digest:sha,text:line(src,i)}}
  end
  events<<{kind:,owner:,single:,field:,deps:}
end
# Derive client names from lexical uses rather than RBS inventory.
sources.each do |path,(_,src)|
  next unless path.start_with?("app/")
  at=src.index{|s|s.match?(/\Aclass [\w:]+ </)}
  next unless at
  owner="::"+src[at].split.fetch(1)
  src.each_with_index do |s,i|
    if s.start_with?("include ")
      s.delete_prefix("include ").split(", ").each do |part|
        next unless %w[Authentication Leafable].include?(part)
        file=part=="Authentication" ? "app/controllers/concerns/authentication.rb" : "app/models/leafable.rb"
        body=sources.fetch(file).last
        body.each_with_index do |stmt,j|
          next unless stmt.start_with?("helper_method :","delegate :")
          add.call(stmt.split.first,owner,false,stmt,{path=>[at+1,i+1],file=>[1,body.index("included do")+1,j+1]})
        end
      end
    elsif s.start_with?("helper_method :","delegate :")
      add.call(s.split.first,owner,false,s,{path=>[at+1,i+1]})
    elsif s.start_with?("positioned_within ")
      file="app/models/concerns/positionable.rb"
      body=sources.fetch(file).last
      body.each_with_index do |stmt,j|
        next unless stmt.start_with?("define_method :")
        add.call("positioned",owner,false,stmt,{path=>[at+1,i+1],file=>[1,18,j+1]})
      end
    end
  end
end
file="test/test_helpers/client_metadata_document_test_helper.rb"
add.call("struct","::ClientMetadataDocumentTestHelper::FakeHttp::Response",false,"read_body",{file=>[4,5,6,7]})
paths.first(5).each do |path|
  src=sources.fetch(path).last
  src.each_with_index do |s,i|
    next unless s.match?(/\Adef (self\.)?(deprecator|gem_version|version|html_document_class|html_document_fragment_class)( |$)/)
    add.call("direct","::ActionText",true,s,{path=>[src.index("module ActionText")+1,i+1]})
  end
end
[33,47].each do |i|
  add.call("tag","::ActionText::TagHelper",false,line(sources.fetch(paths[5]).last,i),{paths[5]=>[6,7,33,i].uniq})
end
[463,466,476,480,484].each do |i|
  add.call("isolate","::ActionText",true,line(sources.fetch(paths.last).last,i),
    {paths[2]=>[11,13],paths.last=>[452,459,i,*([470] if i==466)]})
end
p events.group_by{|x|x[:kind]}.transform_values(&:size)
File.write(out,JSON.generate(events))
