require "rbs"
require "digest"
require "json"
out,base=ARGV
raise unless Digest::SHA256.file(base).hexdigest=="07e90b07cc7f7e7c56dd583563c3b6ed8427e98abab2f224253a8dc6b8ebd9a3"
def parse(file)
  RBS::Parser.parse_signature(File.read(file)).last.flat_map do |d|
    d.members.grep(RBS::AST::Members::MethodDefinition).map{|m|[[d.name.to_s,m.name.to_s],m]}
  end
end
prior=parse(base).map(&:first)
expected={
  "::CommentVoteHydrator::StoryThreadWindow"=>{"size"=>"::Integer"},
  "::FlaggedCommenters"=>{"interval"=>"::String | nil","period"=>"::Time | ::ActiveSupport::TimeWithZone","cache_time"=>"::ActiveSupport::Duration"},
  "::Message"=>{"recipient_username"=>"::String | nil"},
  "::Search"=>{"what"=>"::Symbol","order"=>"::Symbol","page"=>"::Integer","searcher"=>"::User | nil","invalid_because"=>"nil | ::String"}
}
want=expected.flat_map{|o,ms|ms.map{|name,t|[[o,name],t]}}.to_h
raise unless (prior & want.keys).empty?
%w[normal allocate shadow].each do |mode|
  file="#{out}/#{mode}.rbs"
  pairs=parse(file)
  raise unless pairs.size==10 && pairs.map(&:first).sort==want.keys.sort
  count=0
  pairs.each do |k,m|
    raise unless m.kind==:instance && !m.visibility && m.overloads.one?
    mt=m.overloads.first.method_type
    t=want.fetch(k)
    if mode!="normal" && !t.include?("nil")
      t+=" | nil"
      count+=1
    end
    raise unless mt.type.return_type.to_s==t && mt.to_s==RBS::Parser.parse_method_type("() -> (#{t})").to_s
  end
  p [mode,count,Digest::SHA256.file(file).hexdigest]
end
