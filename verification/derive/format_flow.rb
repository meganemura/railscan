# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "f8e357305176d05f9b438b3fa69e69edc04058dbf115a37f72806fe05c0e29be"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "ee7598f5810d161c7d4c3d04e9b695f221eb83355f96c6ab6566b61d1c322340"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
def walk(n,&f)
  f.call(n)
  n.compact_child_nodes.each { walk(_1,&f) }
end

def exits(n)
  case n
  when nil then ["implicit"]
  when Prism::StatementsNode then exits(n.body.last)
  when Prism::ElseNode then exits(n.statements)
  when Prism::IfNode then exits(n.statements)+exits(n.subsequent)
  when Prism::UnlessNode then exits(n.statements)+exits(n.else_clause)
  when Prism::InstanceVariableWriteNode then exits(n.value)
  when Prism::StringNode,Prism::InterpolatedStringNode then ["literal"]
  when Prism::IntegerNode then ["integer"]
  when Prism::AndNode
    left_types = exits(n.left)
    throw :hold unless left_types == ["redirect"] || left_types == ["render"]
    exits(n.right)
  when Prism::TrueNode then ["truth"]
  when Prism::FalseNode then ["falsity"]
  when Prism::NilNode then ["implicit"]
  when Prism::ReturnNode
    throw :hold if n.arguments && n.arguments.arguments.size != 1
    exits(n.arguments&.arguments&.first)
  when Prism::CallNode
    throw :hold if n.receiver || n.block
    case n.name
    when :raise then []
    when :head then ["head"]
    when :render then ["render"]
    when :redirect_to,:redirect_back_or_to then ["redirect"]
    else throw :hold
    end
  else throw :hold
  end
end

def extract(r)
  catch(:hold) do
    body = r[:node].body
    early = []
    walk(body) do |n|
      throw :hold if %i[break_node next_node redo_node retry_node yield_node lambda_node def_node].include?(n.type)
      early.concat(exits(n)) if Prism::ReturnNode === n
    end
    last = body.body.last
    formats = []
    handlers = if Prism::CallNode === last && last.name == :respond_to
      b = last.block
      throw :hold unless !last.receiver && !last.arguments && Prism::BlockNode === b && b.parameters&.slice == "|format|"
      calls = b.body.body.dup
      calls.shift if Prism::LocalVariableWriteNode === calls.first
      throw :hold if calls.empty?
      calls.map do |call|
        throw :hold unless Prism::CallNode === call && call.receiver&.slice == "format" &&
          !call.arguments && %i[html json rss any].include?(call.name) &&
          (!call.block || (Prism::BlockNode === call.block && !call.block.parameters))
        formats << call.name
        exits(call.block&.body)
      end
    else
      [exits(last)]
    end
    throw :hold unless formats.uniq == formats
    {early:early,handlers:handlers,formats:formats}
  end
end

laws = {
  "integer"=>"Integer literal", "raise"=>"ordinary raise cannot return",
  "truth"=>"true literal", "falsity"=>"false literal", "head"=>"head normal true",
  "literal"=>"string or ivar assignment value",
  "render"=>"nonstreaming ordinary HTML/JSON/RSS/text returns String subtype",
  "redirect"=>"Rails redirect_to / redirect_back_or_to returns Integer status",
  "implicit"=>"empty exit or negotiated format without handler returns nil",
  "collector"=>"negotiation raises or executes registered no-arg response",
  "dispatch"=>"stable Rails and app definitions, no nonlocal overrides"
}
raise unless (cut-laws.keys).empty?
plans = defs.filter_map do |i,r|
  next if a[i].last || !r[:params].empty? || !r[:path].start_with?("app/controllers/") ||
    r[:key][1] != "instance" || !(Prism::StatementsNode === r[:node].body)
  last = r[:node].body.body.last
  next unless last
  p = extract(r)
  next unless p && !(p[:handlers].flatten + p[:early]).empty?
  deps = (p[:early]+p[:handlers].flatten+["dispatch"]).uniq
  deps << "collector" unless p[:formats].empty?
  extra = []
  registrations = []
  walk(r[:node].body) do |n|
    if Prism::CallNode === n && n.receiver&.slice == "format"
      registrations << [n.name,n.location.start_offset,n.location.end_offset]
      extra << "collector"
    end
    extra << "raise" if Prism::CallNode === n && n.name == :raise
    extra << "redirect" if Prism::AndNode === n && Prism::CallNode === n.left && [:redirect_to,:redirect_back_or_to].include?(n.left.name)
    extra << "render" if Prism::AndNode === n && Prism::CallNode === n.left && n.left.name == :render
  end
  deps |= extra
  p.merge(registrations:registrations,slot:i,key:r[:key],source:r[:body],deps:deps)
end
Dir.mkdir(out)
input = "#{out}/paths.json"
File.write(input,JSON.generate(plans.map { _1.slice(:early,:handlers) }))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/FormatExit.lean",input)
raise log unless ok.success?
plans.zip(JSON.parse(log.lines.last)).each do |plan,types|
  i = plan[:slot]
  raise if types.empty?
  plan[:types] = types
  next unless (plan[:deps]&cut).empty?
  owner,_,name = plan[:key]
  a[i][1] = types.join(" | ")
  kind = defs[i][:path].include?("/concerns/") ? "module" : "class"
  fragment << "#{kind} #{owner}\n  #{[89,154,187].include?(i) ? 'private ' : ''}def #{name}: () -> (#{a[i].last})\nend\n"
end
stats = rows.map do |r|
  n = r[:slots].count { a[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:a.count(&:last),total:a.size,verified:[])
text = File.read("#{prior}/candidate.rbs")+fragment
RBS::Parser.parse_signature(text)
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/exits.json",JSON.pretty_generate({plans:plans,laws:laws,digest:digest,cut:cut,stats:stats,log:log}))
p stats
