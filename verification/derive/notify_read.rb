require "json"
require "rbs"
require "open3"
file,out = ARGV
signatures = RBS::Parser.parse_signature(File.read(file)).last.flat_map do |d|
  next [] unless d.name.to_s == "::NotifyCommentJob"
  d.members.filter_map do |m|
    next unless [:deliver_mention_notifications,:deliver_reply_notifications].include?(m.name)
    raise unless m.kind == :instance && m.overloads.one?
    mt = m.overloads.first.method_type
    f = mt.type
    raise unless mt.type_params.empty? && !mt.block && f.required_positionals.one? &&
      f.optional_positionals.empty? && !f.rest_positionals && f.trailing_positionals.empty? && !f.has_keyword?
    {owner:d.name.to_s,name:m.name.to_s,args:f.required_positionals.map { _1.type.to_s },result:f.return_type.to_s}
  end
end
raise unless signatures.map { _1[:name] }.uniq.size == 2 && signatures.size == 2
s = signatures.first
controls = [s.merge(owner:"::Other"),s.merge(result:"::Array[::Comment]"),s.merge(args:[]),s.merge(name:"other")]
File.write(out,JSON.generate(signatures+controls))
log,ok = Open3.capture2("lean","--run","#{__dir__}/NotifySemantics.lean",out)
raise log unless ok.success? && JSON.parse(log.lines.last) == [true,true,false,false,false,false]
puts log
