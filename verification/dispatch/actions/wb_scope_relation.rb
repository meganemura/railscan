require "fileutils"
require "rbs"
require "json"
require "digest"
base,out = ARGV
raise if File.exist?(out)
proof = JSON.parse(File.read(base+".json"))
raise unless proof["projected"]=="::String" && proof["revoked"].empty?
FileUtils.cp_r(base,out)
file = out+"/oauth/scoped/class_methods.rbs"
src = File.read(file)
proof["original"] = Digest::SHA256.hexdigest(src)
rows = src.lines.grep(/^  def (grantable_scope|without_admin): /)
raise unless rows.size==2
rows.each do |line|
  signature = line.split(": ",2).last
  raise unless signature.start_with?("(::String? scope") && signature.end_with?(" -> ::String?\n")
  src.sub!(line,line.gsub("::String?", "::String")+"    | "+signature)
end
RBS::Parser.parse_signature(src)
File.write(file,src)
proof["relation"] = "String input -> String output, nullable input -> nullable output"
# Independent path certificate. States are nil or String, not constants.
# An exception escaping the callback has no normal action continuation.
def paths(halt:,normalize:,preserve:,stable:)
  outcomes = {}
  %w[reject_response reject_challenge rescued normalized stripped].each do |branch|
    states = case branch
    when "normalized" then normalize ? [:string] : [:nil,:string]
    when "stripped" then normalize && preserve ? [:string] : [:nil,:string]
    else halt ? [] : [:nil,:string]
    end
    states |= [:nil] unless stable || states.empty?
    outcomes[branch] = states.flat_map do |state|
      # READ literal, or grantable_scope returns FULL or its input.
      [:string,state] + (preserve ? [] : [:nil])
    end.uniq
  end
  outcomes
end
deps = {halt:true,normalize:true,preserve:true,stable:true}
cert = paths(**deps)
raise unless cert.values.flatten.uniq == [:string]
counter = deps.keys.to_h do |key|
  failures = paths(**deps.merge(key=>false)).select { |_,v| v.include?(:nil) }
  raise if failures.empty?
  [key,failures]
end
proof["callback"] = {owner:"Oauth::AuthorizationsController",action:"create",registration:23,
  reject:[81,83,93], normalize:85, strip:90, transfer:109, sink:31,
  assumptions:deps, normal:cert, withdrawal:counter,
  limit:"manual control-flow abstraction for frozen source; no global ivar invariant"}
File.write(out+".json",JSON.pretty_generate(proof))
