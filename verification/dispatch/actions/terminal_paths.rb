require "prism"
require "json"
require "digest"
require "fileutils"
require "rbs"

def frozen_prefix(body)
  first,call,*rest=body
  return unless Prism::LocalVariableWriteNode === first && Prism::StringNode === first.value && first.value.frozen?
  return unless Prism::CallNode === call && call.name==:<< && !call.block && !call.safe_navigation?
  return unless Prism::LocalVariableReadNode === call.receiver && call.receiver.name==first.name
  return unless call.arguments&.arguments&.one? && Prism::StringNode === call.arguments.arguments.first
  ["bot",{rule:"ordinary String#<< on frozen receiver raises FrozenError",write:first.location.start_offset,
    failure:call.location.start_offset,unreachable:rest.map { _1.location.start_offset },normal:false}]
end

def request_origin(body,facts,hosts,root)
  return unless ENV["FORM_SESSION"]=="1" && body.one? && Prism::OrNode === body.first
  choice=body.first
  return unless Prism::OrNode === choice.left
  env=choice.left.left
  fallback=choice.left.right
  path=choice.right
  return unless Prism::CallNode === env && env.name==:[] && env.receiver&.slice=="request.env" &&
    env.arguments&.arguments&.one? && env.arguments.arguments.first.slice=='"omniauth.origin"'
  return unless Prism::CallNode === fallback && fallback.name==:stored_location_for && !fallback.receiver && !fallback.block
  return unless Prism::CallNode === path && !path.receiver && !path.arguments && facts["route_helpers"].include?(path.name.to_s)
  return unless hosts.all? { |h| (h["defined"].keys & ["request","stored_location_for",path.name.to_s]).empty? }
  lock=File.read("#{root}/Gemfile.lock")
  archives=%w[omniauth rack devise].to_h do |name|
    sha=lock[/^  #{name} \([^)]+\) sha256=(\h+)$/,1]
    [name,sha]
  end
  return unless archives.values==%w[42a05b0496f0d22e1dd85d42aaf602f064e36bb47a6826a27ab55e5ba608763c 8235c1d08f0c461bedcff4413bbeba888173e5b09e1332ae951c98f0ee460dcc d605f2b85854e74e56ee789e2d398702bc2d06e6bcd894717a670a3199c74cc1]
  inputs=facts.dig("inputs","files").select { |k,_| k.match?(%r{config/initializers/(devise|cookies_serializer|session_store)\.rb$}) }
  return unless inputs.all? { |key,sha| Digest::SHA256.file("#{root}/#{key}").hexdigest==sha }
  ["(::String | ::Array[::request_value] | ::Hash[::String, ::request_value])",
    {rule:"truthy origin or stored location or route helper",archives:,inputs:,normal:true,
     assumptions:["source archives match actual runtime", "origin from URL-encoded request, referer, or absent",
       "only string keys with string/nil/nested array/hash values survive session; Devise stores String or nil",
       "no upload, different middleware, historical hybrid cookie outside this grammar or alternate writers"]}]
end

root,prefix,saved,prior,dest=ARGV
raise if File.exist?(dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
controllers=facts["controllers"].to_h { [_1["name"],_1] }
FileUtils.cp_r(prior,dest)
changes=JSON.parse(File.read(prefix+".json")).filter_map do |r|
  next unless r["match"] && r["hosts"].any?
  path="#{dest}/#{r['file']}"
  text=File.read(File.file?(path) ? path : "#{saved}/full/sig/sigfactory/#{r['file']}")
  pattern=/^(  (?:private )?def #{Regexp.escape(r["name"])}: .* -> )untyped$/
  next unless text.scan(pattern).one?
  src=File.binread("#{root}/#{r['path']}")
  raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
  node=Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset==r["byte"] }
  next unless !node.receiver && Prism::StatementsNode === node.body
  hosts=r["hosts"].map { controllers.fetch(_1) }
  type,dep=frozen_prefix(node.body.body) || request_origin(node.body.body,facts,hosts,root)
  next unless type
  text.sub!(pattern) { "#{$1}#{type}" }
  if dep[:archives]
    text << "\ntype request_value = ::String | nil | ::Array[::request_value] | ::Hash[::String, ::request_value]\n"
  end
  RBS::Parser.parse_signature(text)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path,text)
  r.slice("owner","name","byte","sha","path","hosts").merge(type:,dep:)
end
p changes.map { [_1["name"],_1[:type]] }
File.write(dest+".json",JSON.pretty_generate({changes:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  warning:"bot is no normal return, never credit it as a newly inferred value"}))
