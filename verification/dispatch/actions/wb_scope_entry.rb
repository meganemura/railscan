require "digest"
require "json"
require "prism"
require "rbs"
require "fileutils"

root,full,base,out = ARGV
raise if File.exist?(out)
boot = Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot == "b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files = JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
edges = Hash.new { |h,k| h[k] = [] }
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest == id
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && %i[generate! without_admin grantable_scope granted_scope normalize_scope].include?(n.name)
      edges[n.name] << [path,n.location.start_line,n.receiver&.slice,id]
    end
    false
  end
end
raise unless edges[:without_admin].size == 2 && edges[:grantable_scope].size == 2
sources = {}
def read(base,stem,sources)
  src = File.read("#{base}/oauth/#{stem}.rbs")
  sources[stem] = Digest::SHA256.hexdigest(src)
  src
end
revoked = ENV.fetch("REVOKE","").split
revoked << "nonnull" unless ENV["STRICT"] || ENV["WIDE"]
libs = read(base,"scoped/class_methods",sources)
def contract(src,name,type)
  rows = src.lines.grep(/^  def #{name}: /)
  rows.one? && rows.first.chomp.end_with?(" -> "+type)
end
revoked << "normalize" unless contract(libs,"normalize_scope","::String")
revoked << "audience" unless contract(read(base,"mcp_server",sources),"audience_for","(::String | nil)")
%w[device_grant authorization_code access_token refresh_token].each do |stem|
  src = read(base,stem,sources)
  revoked << "normalize" unless src.include?("extend ::Oauth::Scoped::ClassMethods")
  readers = src.lines.grep(/^  (?:%a\{pure\} )?def scope: /)
  revoked << "readers" unless readers.any? && readers.all? { _1.match?(/ -> ::String\??$/) }
end
FileUtils.cp_r(base,out)
changes = []
def edit(out,stem,name,from,to,deps,revoked,changes)
  path = "#{out}/oauth/#{stem}.rbs"
  src = File.read(path)
  rows = src.lines.select { _1.match?(/^  (private )?def #{Regexp.escape(name)}: /) }
  raise name unless rows.one? && rows.first.include?(from)
  missing = (deps+["closed"]) & revoked
  changes << [stem,name,from,to,deps+["closed"],missing]
  return unless missing.empty?
  src.sub!(rows.first,rows.first.sub(from,to))
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
projected = ENV["STRICT"] ? "::String" : "::String?"
plans = [
  ["device_grant","self.generate!","scope: untyped","scope: ::String",%w[normalize]],
  ["authorization_code","self.generate!","?audience: untyped","?audience: ::String?",%w[audience callback]],
  ["authorizations_controller","granted_scope"," -> untyped\n"," -> #{projected}\n",%w[normalize callback transfer]],
  ["authorization_code","self.generate!","scope: untyped","scope: #{projected}",%w[normalize callback transfer nonnull]]
]
%w[grantable_scope without_admin].each do |name|
  plans << ["scoped/class_methods",name,"untyped scope","::String? scope",%w[normalize readers callback]]
  plans << ["scoped/class_methods",name," -> untyped\n"," -> ::String?\n",%w[normalize readers callback transfer]]
end
plans.each { |plan| edit(out,*plan,revoked,changes) }
File.write(out+".json",JSON.pretty_generate({boot:,projected:,edges:,sources:,changes:,revoked:,
  assumptions:{closed:"frozen entries, stable concern dispatch and defaults",
    callback:"create follows successful validation, refusal halts, ivars preserved",
    transfer:"each transform returns input or String constant, nonnil preserved",
    normalize:"normalize_scope returns String", readers:"including unsaved String?"},
  holds:["unvalidated request fields"],verified:false,rename:false}))
p revoked
