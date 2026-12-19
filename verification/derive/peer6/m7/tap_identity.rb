require "rails-html-sanitizer"
require "prism"
require "json"
require "digest"
require "open3"
require "rbs"

def pinned(path,sha)
  src = File.read(path)
  raise path unless Digest::SHA256.hexdigest(src) == sha
  src
end
def nodes(root)
  list = [root]
  list.each { |n| list.concat(n.compact_child_nodes) }
end
def definition(method,sha)
  path,line = method.source_location
  tree = Prism.parse(pinned(path,sha))
  raise unless tree.success?
  nodes(tree.value).grep(Prism::DefNode).find { |d| d.name == method.name && d.location.start_line == line } or raise path
end
app = "verification/targets/writebook/app/models/html_scrubber.rb"
app_sha = "27ff4884f8494ca26bd2970033dfbc56096e118d23d3d4b7b8f57f0bbb02ae84"
lib_sha = "c072ce989ec18761dfb0f0b45efd92637469a8d60ede9a817faae1713571cd43"
pinned(app,app_sha)
load app
raise unless Gem.loaded_specs.fetch("loofah").version.to_s == "2.25.3"
child = HtmlScrubber.instance_method(:scrub)
parent = child.super_method
body = definition(parent,lib_sha).body
returns = nodes(body).grep(Prism::ReturnNode).map do |r|
  raise unless r.arguments.arguments.one?
  r.arguments.arguments.first
end
exits = (returns + [body.body.last]).map do |n|
  raise unless Prism::ConstantReadNode === n
  n.name.to_s
end
tap = definition(child,app_sha).body
call = tap.body.fetch(0)
raise unless tap.body.one? && call.name == :tap && Prism::ForwardingSuperNode === call.receiver &&
  !call.arguments && Prism::BlockNode === call.block
local = nodes(call.block).none? { |n| Prism::ReturnNode === n || Prism::BreakNode === n || Prism::RedoNode === n }
tokens = %i[STOP CONTINUE].map { |k| Loofah::Scrubber.const_get(k,false) }
cert = {exits:,localBlock:local,distinct:!tokens.first.equal?(tokens.last),
  dispatch:parent.owner == Rails::HTML::PermitScrubber && tokens.all? { |t| t.method(:tap).owner == Kernel && t.frozen? }}
src = pinned("tmp/r91/rolefull2/final/sig/html_scrubber.rbs","bc5881bc424c0680613fb290e3348d862f26232668182f65621d5829db70f6ff")
member = RBS::Parser.parse_signature(src).last.first.members.find { |m| m.name == :scrub }
raise unless member.overloads.one? && member.overloads.first.method_type.type.return_type.to_s == "untyped"
samples = %w[div xyz].map do |tag|
  node = Nokogiri::HTML.fragment("<#{tag}></#{tag}>").children.first
  v = HtmlScrubber.new.scrub(node)
  tokens.index { |t| t.equal?(v) }
end
raise unless samples == [1,0]
file = ARGV.fetch(0)
cases = [cert,cert.merge(exits:exits+["OTHER"]),cert.merge(localBlock:false),cert.merge(dispatch:false),cert.merge(distinct:false),cert.merge(exits:[]),cert.merge(exits:exits.reject { |s| s == "STOP" })]
File.write(file,JSON.pretty_generate(cases))
log,status = Open3.capture2e("lean","--run","#{__dir__}/TapIdentity.lean",file)
puts log
raise unless status.success? && JSON.parse(log.lines.last) == [true,false,false,false,false,false,false]
p cert
