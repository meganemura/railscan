# frozen_string_literal: true
require "digest"
require "json"
require "fileutils"
require "rbs"

# Isolated conditional experiment. Preserve all input and block types.
full,rails,out = ARGV
sha = Digest::SHA256.file(rails).hexdigest
raise "review changed Rails contract" unless sha == "28bc2816c78f17fe10d8854fb9772a57c378e1e90ddff64f7d1cf4aa1fa88abb"
rel = "active_record/relation.rbs"
source = File.read(File.join(full,"sig/sigfactory",rel))
decl, *others = RBS::Parser.parse_signature(source).last
raise unless others.empty? && decl.name.to_s == "::ActiveRecord::Relation"
lines = source.lines
rules = {"update_all"=>606,"delete_all"=>1081}.map do |name,line|
  matches = decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.kind==:instance && _1.name.to_s==name }
  raise unless matches.one? && matches.first.overloads.one? && !matches.first.overloading?
  loc = matches.first.location
  before = lines.fetch(loc.start_line-1).chomp
  raise unless loc.start_line == loc.end_line && before.end_with?(" -> untyped")
  after = before.delete_suffix("untyped")+"::Integer"
  lines[loc.start_line-1] = after+"\n"
  {name:,line:,before:,after:,normal:"none returns 0, otherwise synchronous adapter affected rows through tap; errors excluded"}
end
RBS::Parser.parse_signature(lines.join)
raise if File.exist?(out) || File.exist?(out+".json")
FileUtils.mkdir_p(File.join(out,"active_record"))
File.write(File.join(out,rel),lines.join)
File.write(out+".json",JSON.pretty_generate(boot:Digest::SHA256.file(File.join(full,"facts.json")).hexdigest,
  evidence:[],contracts:rules,rails:sha,signature:Digest::SHA256.hexdigest(source),
  revoke:"boot, signature, Rails, adapter count, standard lookup or tap changes; no claim about association overrides"))
