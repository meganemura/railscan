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
edges = []
definitions = []
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest == id
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && n.name == :press
      a = n.arguments.arguments.first
      edges << [path,n.location.start_line,n.receiver.slice,a.receiver&.slice,a.name,id]
    elsif Prism::DefNode === n && n.name == :new_leafable
      definitions << [path,n.location.start_line,id]
    end
    false
  end
end
raise unless edges.map { _1[1,4] }.sort == [[15,"@book",nil,:new_leafable],[35,"book","Page",:new],[39,"book","Section",:new]]
raise unless definitions.size == 4
inputs = {}
read = lambda do |stem|
  src = File.read(base+"/"+stem+".rbs")
  inputs[stem] = Digest::SHA256.hexdigest(src)
  src
end
blocked = ENV.fetch("REVOKE","").split
types = %w[Page Picture Section]
types.each do |name|
  src = read.call(name.downcase+"s_controller")
  blocked << "controller" unless src.lines.grep(/def new_leafable: /).map { _1.chomp.split(" -> ").last } == ["(::#{name} & ::#{name}::_Unsaved)"]
end
book = read.call("book")
demo = read.call("demo_content")
leaf = read.call("leaf")
blocked << "press" unless book.lines.grep(/^  def press:/).map { _1.chomp.split(" -> ").last } == ["::Leaf"]
blocked << "reader" unless leaf.lines.grep(/^  def page:/).map(&:strip) == ["def page: () -> ::Page?"]
blocked << "demo" unless demo.include?("def self.load_markdown_page: (::Book book,")
ledger = []
unless (blocked & %w[closed controller demo]).any?
  book.sub!("def press: (untyped leafable,", "def press: ((::Page | ::Picture | ::Section) leafable,") or raise
  ledger << "Book#press leafable"
end
if (blocked & %w[closed demo press reader preserve]).empty?
  line = demo.lines.grep(/def self.load_markdown_page:/).fetch(0)
  raise unless line.end_with?(" -> untyped\n")
  unless blocked.include?("result")
    demo.sub!(line,line.sub(/ -> untyped$/, " -> ::Page")) or raise
    ledger << "load_markdown_page result"
  end
  demo.sub!("def self.attach_images: (untyped page)", "def self.attach_images: (::Page page)") or raise
  ledger << "attach_images page"
end
FileUtils.cp_r(base,out)
{"book"=>book,"demo_content"=>demo}.each do |stem,src|
  RBS::Parser.parse_signature(src)
  File.write(out+"/"+stem+".rbs",src)
end
File.write(out+".json",JSON.pretty_generate({boot:,edges:,definitions:,inputs:,ledger:,blocked:,verified:false,rename:false,
 assumptions:{closed:"frozen normal dispatch, no external calls",controller:"only three concrete action owners, scalar constructor shapes",
 demo:"non-array Page and Section construction",press:"normal result Leaf",
 reader:"delegated_type page matches Page target",preserve:"merged leafable unchanged through callbacks and immediate read; not after edit or reload"}}))
p ledger
