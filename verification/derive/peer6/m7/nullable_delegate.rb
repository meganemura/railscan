require "rbs"
require "digest"
require "active_support"
require "active_support/core_ext/module/delegation"
root="verification/targets/lobsters"
dir=ARGV.fetch(0)
def pin(file,hash)
  source=File.read(file)
  raise file unless Digest::SHA256.hexdigest(source)==hash
  source
end
schema=pin("#{root}/db/schema.rb","4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
src=pin("#{root}/app/models/mod_note.rb","71e26e211122c62b944fd5d33536b8c75dda5075c195e1145714a93a83524edd")
pin("#{root}/app/models/user.rb","16190541aabeb5878a858240f672916995dc608d4d88dc4f23b75420e009c304")
raise unless schema.lines[527].include?('create_table "users"') &&
  schema.lines[528].strip=='t.string "username", limit: 50, collation: "NOCASE"' &&
  src.include?("belongs_to :user,") && src.lines[17].strip=="delegate :username, to: :user"
class NoteProbe
  attr_accessor :user
  delegate :username, to: :user
end
p=NoteProbe.new
begin
  p.username
  raise "missing receiver returned"
rescue ActiveSupport::DelegationError
end
p.user=Struct.new(:username).new(nil)
raise unless p.username.nil?
p.user.username="sample"
raise unless p.username=="sample"
base=pin("#{dir}/hydrator_general.rbs","deb79ee52eddcfe22f4e3e4e65e223747f283105facc8c457c4363bad4ebdfd7")
file="#{dir}/delegated.rbs"
File.write(file,base+"class ::ModNote\n  def username: () -> ::String?\nend\n")
decl=RBS::Parser.parse_signature(File.read(file)).last.last
raise unless decl.name.to_s=="::ModNote" && decl.members.one? && decl.members.first.name==:username &&
  decl.members.first.overloads.first.method_type.to_s=="() -> ::String?"
