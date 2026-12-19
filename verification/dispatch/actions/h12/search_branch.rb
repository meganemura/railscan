require "json"
require "rbs"
require "digest"
require "prism"
out=ARGV.fetch(0)
file="app/controllers/search_controller.rb"
source=File.read("#{out}/#{file}")
pins=JSON.parse(File.read("#{out}/reader-proof.json")).fetch("pins")
pins.each{|p,h|raise unless Digest::SHA256.file("#{out}/#{p}").hexdigest==h}
raise unless pins[file]=="c88bc4d3499fd321ecfc5b01206e0a44c4c7f7fca93ea3f01fef54990f6a8ebc"
raise unless pins["app/models/search.rb"]=="e5a770d7218b0b8eab8de38d9416699c2fc1c78f79cac53a2fac509d817ea02d"
contract=<<~RBS
  interface _TopicIteration
    def map: [A] () { (::Topic) -> A } -> ::Array[A]
    def each: () { (::Topic) -> void } -> self
  end
  interface _StorySearch
    def results: () -> ::_TopicIteration
  end
RBS
RBS::Parser.parse_signature(contract)
sites=[]
tree=Prism.parse(source).value
branch=tree.breadth_first_search{|n|Prism::IfNode===n && n.predicate.slice=="@search.what == :stories"}
branch.statements.breadth_first_search do |n|
  if Prism::CallNode===n && n.name==:results && n.receiver&.slice=="@search"
    sites<<[n.receiver.location.start_offset,"@search","+::Search","::_StorySearch"].join("\t")
  end
  false
end
raise unless sites.size==2
proof=JSON.parse(File.read("#{out}/search-exits.json"))
raise unless proof.fetch("pin")==pins.fetch("app/models/search.rb")
row=proof.fetch("rows").find{|r|r.fetch("name")=="results"}
deps=row.fetch("needs")+%w[results standard_none]
held=ENV.fetch("HOLD","").split(",")
raise unless proof.fetch("hold")==held
active=row.fetch("active") && (deps&held).empty?
expected=row.fetch("active") ? row.fetch("type") : "untyped"
raise unless File.readlines("#{out}/sig/sigfactory/search.rbs").include?("  def results: () ?{ (?) -> untyped } -> #{expected}\n")
File.write("#{out}/search-branch.json",JSON.pretty_generate({file:,pins:,deps:,held:,active:,sites:,verified:false}))
File.write("#{out}/sig/search_iteration.rbs",active ? contract : "")
File.write("#{out}/iteration.tsv",active ? [file,*sites].join("\n")+"\n\n"+source : "")
p sites
