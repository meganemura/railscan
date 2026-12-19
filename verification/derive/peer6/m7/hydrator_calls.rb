require "active_record"
require "active_support/core_ext/module/delegation"
require "digest"
require "rbs"
dir=ARGV.fetch(0)
def pin(path,sha)
  src=File.read(path)
  raise path unless Digest::SHA256.hexdigest(src)==sha
  src
end
base=pin("#{dir}/literal/sig/response.rbs","a327ef2a53ec796f85700e9c820fd7ba8bb1d44ca398a116ec4016874d6f72e7")
history=pin("tmp/r74/fix/candidate.rbs","07e90b07cc7f7e7c56dd583563c3b6ed8427e98abab2f224253a8dc6b8ebd9a3")
raise unless history.include?("class ::CommentVoteHydrator\n  private def initialize: (::Array[::Comment?] | ::ActiveRecord::Relation, ::User?) -> (void)")
file=File.expand_path("verification/targets/lobsters/app/models/comment_vote_hydrator.rb")
src=pin(file,"a747ceafa52f8b1c4fdf3fcf4d032a321c443e16337ff4cc5aa6d31fb9a074dc")
raise unless src.lines[8].strip=="delegate :size, :length, :empty?, :any?, to: :@comments" &&
  src.lines[11].strip=="@comments = comments" && src.lines[72].strip=="alias_method :length, :size"
require file
k=CommentVoteHydrator
w=k::StoryThreadWindow
a=w.public_instance_method(:length)
raise unless a.owner==w && a.original_name==:size && a==w.public_instance_method(:size)
raise unless w.new(nil,0,4).length==4
%i[size length empty? any?].each do |name|
  m=k.public_instance_method(name)
  raise name.to_s unless m.owner==k && m.source_location==[file,9]
end

raise unless ActiveRecord::VERSION::STRING=="8.1.4.1"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:probe_rows){|t|t.integer :category}
class ProbeRow < ActiveRecord::Base; end
[1,1,2].each{|category|ProbeRow.create!(category:)}
g=k.new(ProbeRow.group(:category),nil)
raise unless g.size=={1=>2,2=>1}
raise unless g.length==2 && g.size==2
[[],[nil],ProbeRow.all,ProbeRow.none,ProbeRow.group(:category)].each do |obj|
  h=k.new(obj,nil)
  raise unless [true,false].include?(h.any?) && [true,false].include?(h.empty?) && Integer===h.length
end
def rows(raw)
  RBS::Parser.parse_signature(raw).last.flat_map do |decl|
    decl.members.map{|m|[decl.name.to_s,m.name.to_s,m.kind,m.overloads.map{|o|o.method_type.to_s}]}
  end
end
before=rows(base)
owner="::CommentVoteHydrator"
nested=owner+"::StoryThreadWindow"
raise unless before.include?([nested,"size",:instance,["() -> ::Integer"]])
%w[general plain].each do |mode|
  output="#{dir}/hydrator_#{mode}.rbs"
  File.write(output,base+File.read("#{dir}/#{mode}_calls.rbs"))
  after=rows(File.read(output))
  names=mode=="general" ? %w[length empty? any?] : %w[size length empty? any?]
  expected=names.map{|n|[owner,n,:instance,[n.end_with?("?") ? "() -> bool" : "() -> ::Integer"]]}
  expected<<[nested,"length",:instance,["() -> ::Integer"]]
  raise unless after==before+expected && after.map{|r|r.take(3)}.uniq.size==after.size
  p [mode,before.size,after.size]
end
