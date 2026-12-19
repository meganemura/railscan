require "digest"
require "json"
require "prism"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
pins = {"app/controllers/search_controller.rb"=>"c88bc4d3499fd321ecfc5b01206e0a44c4c7f7fca93ea3f01fef54990f6a8ebc",
        "app/models/search.rb"=>"e5a770d7218b0b8eab8de38d9416699c2fc1c78f79cac53a2fac509d817ea02d"}
pins.each { |path,pin| raise unless Digest::SHA256.file("#{root}/#{path}").hexdigest == pin }
writes = []
Prism.parse_file("#{root}/#{pins.keys.first}").value.breadth_first_search do |n|
  writes << n.location.start_line if Prism::InstanceVariableWriteNode === n && n.name == :@results
  false
end
raise unless writes.sort == [15,24,37]
base = File.read("tmp/pre-read73/search_controller.rbs")
sig = File.read("#{root}/sig/sigfactory/search.rbs")
results = sig.lines.grep(/^  def results:/).fetch(0).split(" -> ").last.strip
raise unless results == "(::Comment::ActiveRecord_Relation | ::Story::ActiveRecord_Relation | ::Array[::Topic])"
common = %w[stable_search_dispatch all_producers standard_hydrator stable_each]
field = common + %w[closed_writes empty_array_preserved no_element_escape]
type = "(#{results} | ::CommentVoteHydrator | nil)"
base.sub!("  @title:", "  @results: #{type}\n  @title:") or raise unless held.intersect?(field)
index_type = "(::Array[::Topic] | ::CommentVoteHydrator | nil)"
base.sub!(/(def index: .* -> )untyped$/, "\\1#{index_type}") or raise unless held.intersect?(common)
File.write("#{root}/sig/sigfactory/search_controller.rbs",base)
File.write("#{root}/search86-proof.json",JSON.pretty_generate({pins:,writes:,field:,common:,type:,index_type:,held:,source:"1522 3d30bf73",memo_hit:%w[invalid_returns_none no_intervening_write]}))
iteration = File.read("tmp/pre-search86.rbs")
unless held.intersect?(common)
  iteration.sub!("def each: () { (::Topic) -> void } -> self","def each: () { (::Topic) -> void } -> ::Array[::Topic]") or raise
end
File.write("#{root}/sig/search_iteration.rbs",iteration)
