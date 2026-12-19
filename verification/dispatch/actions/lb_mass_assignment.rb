# Isolate the consumer contract in a scratch checker input only.
require "rbs"
require "digest"
root,out=ARGV
src=File.read(File.join(root,"sig/sigfactory/mod_mail.rbs"))
%w[self.new update].each do |name|
  member=RBS::Parser.parse_signature(src).last.find{|d|d.name.to_s=="::ModMail"}.members.find do |m|
    RBS::AST::Members::MethodDefinition===m && (m.kind==:singleton ? "self." : "")+m.name.to_s==name
  end
  loc=member.location
  line=loc.source.lines.last
  raise unless line.include?("(::Hash[::String, untyped] attributes)")
  src.insert(loc.end_pos,"\n"+line.sub("::Hash[::String, untyped]","::ActionController::Parameters"))
end
RBS::Parser.parse_signature(src)
File.write(out,src)
