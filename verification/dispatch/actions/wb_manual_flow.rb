require "digest"
require "json"
require "prism"
require "rbs"
require "fileutils"

root,full,base,out = ARGV
raise if File.exist?(out)
boot = Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot == "b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files = JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
edges = Hash.new { |h,k| h[k] = [] }
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest == id
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && %i[create_manual create_book load_markdown_page with_attachment attach_images].include?(n.name)
      edges[n.name] << [path,n.location.start_line,n.receiver&.slice,n.arguments.arguments.map(&:type),id]
    end
    false
  end
end
raise edges.inspect unless edges.transform_values { _1.map { |v| v[1] }.sort } ==
  {create_manual:[15],create_book:[4],load_markdown_page:[25],with_attachment:[11,49],attach_images:[26]}
revoked = ENV.fetch("REVOKE","").split
inputs = {}
read = lambda do |stem|
  s = File.read(base+"/"+stem+".rbs")
  inputs[stem] = Digest::SHA256.hexdigest(s)
  s
end
src = read.call("demo_content")
revoked << "book" unless src.include?("def self.load_markdown_pages: (::Book book)")
revoked << "press" unless read.call("book").lines.grep(/^  def press:/).map { _1.chomp.split(" -> ").last } == ["::Leaf"]
revoked << "page" unless read.call("leaf").lines.grep(/^  def page:/).map(&:strip) == ["def page: () -> ::Page?"]
changes = []
plans = [
  ["create_manual","untyped user","::User user",%w[admin]],
  ["create_book","untyped user","::User user",%w[admin]],
  ["with_attachment","untyped filename",ENV["EXACT"] ? "::String filename" : "::String? filename",%w[capture]],
  ["load_markdown_page","untyped book","::Book book",%w[book]],
  ["load_markdown_page"," -> untyped\n"," -> ::Page?\n",%w[book press page]]
]
plans.each do |name,from,to,needs|
  missing = (needs+["closed"]) & revoked
  changes << [name,from,to,needs,missing]
  next unless missing.empty?
  line = src.lines.select { _1.include?("def self.#{name}:") }
  raise name unless line.one? && line.first.include?(from)
  src.sub!(line.first,line.first.sub(from,to))
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/demo_content.rbs",src)
File.write(out+".json",JSON.pretty_generate({boot:,inputs:,edges:,changes:,verified:false,rename:false,
  assumptions:{closed:"only frozen stable entries",admin:"merged attributes non-array, tap yields User even if save rolled back",
    capture:"standard String#gsub, required group 1, no intervening match",
    book:"book local unchanged",press:"normal press returns Leaf",page:"stable delegated page reader"},
  holds:["User.id may be nil on rollback","Page? cannot justify nonnil attach_images"]}))
p revoked
