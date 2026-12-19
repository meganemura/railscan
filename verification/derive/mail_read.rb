require "rbs"
require "open3"
require_relative "bridge133"
source,rbs,out=ARGV
rows=Bridge133.inventory(source)
members=RBS::Parser.parse_signature(File.read(rbs)).last.select { _1.name.to_s=="::InboxMailbox" }.flat_map(&:members)
pairs=[]
%w[parent sending_user].each do |name|
  key=["::InboxMailbox","instance",name]
  defs=rows.select { _1[:key]==key }
  raise unless defs.one?
  body=defs.first[:node].slice
  writes=body.lines.filter_map do |line|
    rhs=line.strip.delete_prefix("@#{name} = ")
    next if rhs==line.strip
    case rhs
    when "user"
      raise unless body.include?("user = User.find_by(mailing_list_token: user_token)")
      "::User"
    when /\A(Comment|Story)\.where\(short_id: m\[1\]\)\.first\z/
      "::"+$1
    else raise rhs
    end
  end
  methods=members.grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s==name }
  raise unless methods.one? && !writes.empty?
  m=methods.first
  raise unless m.kind==:instance && m.visibility==:private && m.overloads.one?
  sig=m.overloads.first.method_type
  raise unless sig.type.param_to_s.empty? && !sig.block
  decoded=sig.type.return_type.types.map(&:to_s)
  pairs << [writes,decoded]
end
negative=pairs.flat_map { |w,d| d.map { |ty| [w,d-[ty]] } + [[w+["::FalseClass"],d]] }
File.write(out,JSON.generate(pairs+negative))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/MailState.lean",out)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*pairs.size+[false]*negative.size
p [pairs,negative.size]
