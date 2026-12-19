require "rbs"
require "active_support/testing/constant_lookup"
raw=File.read("#{ARGV.fetch(0)}/lookup.rbs")
read=RBS::Parser.parse_signature(raw).last.map do |c|
  raise unless RBS::AST::Declarations::Module===c && c.members.one?
  m=c.members.first
  raise unless m.kind==:instance && m.overloads.one?
  [c.name.to_s,m.name.to_s,m.overloads.first.method_type.to_s]
end
expected=[
  ["ActionMailer","mailer","Class"],
  ["ActionCable::Connection","connection","Class"],
  ["ActionCable::Channel","channel","Class"],
  ["ActionView","helper_class","Module?"],
  ["ActionController","controller_class","Class?"]
].map{|ns,m,t|["::#{ns}::TestCase::Behavior::ClassMethods","determine_default_#{m}","(::String) -> ::#{t}"]}
raise unless read==expected
class GuardProbe
  include ActiveSupport::Testing::ConstantLookup
  TEXT="value"
end
def lookup(name,&block)
  GuardProbe.determine_constant_from_test_name(name,&block)
end
raise unless lookup("StringTest"){|v|Class===v}==String
raise unless lookup("EnumerableTest"){|v|Module===v && !(Class===v)}==Enumerable
raise unless lookup("EnumerableTest"){|v|Class===v}.nil?
raise unless lookup("GuardProbe::TEXT"){|v|Class===v}==GuardProbe
raise unless lookup("GuardProbe::TEXT"){true}=="value"
raise unless lookup("StringTest"){break :escaped}==:escaped
