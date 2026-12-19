require "json"
require "rbs"
require "open3"
path,out=ARGV
decls=RBS::Parser.parse_signature(File.read(path)).last
tags={"nil"=>"nil","true"=>"true","[ ]"=>"empty",
  "::Array[::Hash[::String, ::Integer]]"=>"rows",
  "::Hash[::String, ::String | ::Array[::String]]"=>"headers"}
pairs=[
  ["WalCheckpointJob","checkpoint","checkpoint"],
  ["CommentStat","daily_fill!","insert"],
  ["BackstopMailbox","process","bounce"],
  ["InboxMailbox","required_info","required"],
  ["EmailReplyMailer","set_headers","headers"]
].map do |owner,name,action|
  ms=decls.select { _1.name.to_s=="::"+owner }.flat_map(&:members)
    .grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s==name }
  raise unless ms.one? && ms.first.overloads.one?
  m=ms.first
  raise unless m.kind==(action=="insert" ? :singleton : :instance)
  raise unless (m.visibility==:private)==%w[headers required].include?(action)
  sig=m.overloads.first.method_type
  raise if sig.block
  args=action=="checkpoint" ? "::ActiveRecord::ConnectionAdapters::SQLite3Adapter" : ""
  raise unless sig.type.param_to_s==args
  t=sig.type.return_type
  [action,(RBS::Types::Union===t ? t.types : [t]).map { tags.fetch(_1.to_s) }]
end
bad=pairs.flat_map { |a,d| d.map { |t| [a,d-[t]] } } + [["checkpoint",["empty","nil"]],["headers",["rows"]]]
File.write(out,JSON.generate(pairs+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/AdapterExit.lean",out)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*pairs.size+[false]*bad.size
p [pairs.size,bad.size]
