require "prism"
require "digest"
require "json"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
file="app/models/story.rb"
src=File.read("#{root}/#{file}")
pin=Digest::SHA256.hexdigest(src)
raise unless pin=="5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa"
base=File.read("tmp/pre222.tsv")
record=base.split("\0").find{|r|r.lines.first.chomp==file}
head=record ? record.split("\n\n",2).first : file
proof=[]
stack=[Prism.parse(src).value]
while n=stack.pop
  stack.concat(n.compact_child_nodes)
  next unless Prism::CallNode===n && %i[attributes text].include?(n.name) && n.slice.start_with?("parsed.at_css(")
  line=n.location.start_line
  handler={1191=>1193,1199=>1200,1212=>1225,1313=>1239}.fetch(line)
  raise handler.to_s unless src.lines[handler-1].strip=="rescue"
  deps=%w[standard_nokogiri no_nil_override rescue_standard_error]
  deps<<"closed_canonical" if line==1313
  owner=n.name==:attributes ? "::Nokogiri::XML::Node" : "::Nokogiri::XML::Attr"
  offset=n.location.start_offset
  key="normal:#{n.name}"
  active=!held.intersect?(deps)
  proof<<{line:,handler:,offset:,key:,owner:,deps:,active:,nil_exit:"NoMethodError"}
  head+="\n#{offset}\t#{key}\t#{owner}" if active
end
raise unless proof.size==8
File.write("#{root}/merged.tsv",(base.split("\0")-[record]+[head+"\n\n"+src]).join("\0"))
xml=File.read("tmp/pre222xml.rbs")
xml.sub!("::Hash[::String, ::Nokogiri::XML::Attr]","::Hash[::String, ::Nokogiri::XML::Attr?]") unless held.include?("nullable_attr")
File.write("#{root}/sig/sigfactory/nokogiri.rbs",xml)
body=File.read("tmp/pre222.rbs")
cache=%w[closed_fetch fresh_cache no_escape_mutation string_url pdf_string_or_nil standard_nokogiri]
unless held.intersect?(cache)
  body.gsub!(/^(  def fetched_attributes(?:_html|_pdf)?: .* -> )untyped$/,'\1::Hash[::Symbol, ::String?]')
end
File.write("#{root}/sig/sigfactory/story.rbs",body)
File.write("#{root}/dom222-proof.json",JSON.pretty_generate({pin:,proof:,cache:,held:}))
