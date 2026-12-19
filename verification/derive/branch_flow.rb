# frozen_string_literal: true
require_relative "bridge133"
require_relative "actions"

module BranchFlow
  extend self
  include Actions
  def plain(n)
    throw :hold,"nested transfer" if n.breadth_first_search { |x|
      Prism::ReturnNode === x || Prism::DefNode === x || Prism::RetryNode === x ||
        Prism::RedoNode === x || Prism::EnsureNode === x }
  end

  def lower_branch(n,needed=true)
    case n
    when nil,Prism::NilNode then atom("nil")
    when Prism::StatementsNode
      n.body.map.with_index { |s,i| lower_branch(s,needed && i == n.body.size-1) }
        .reduce { |a,b| binary("seq",a,b) } || atom("nil")
    when Prism::ParenthesesNode then lower_branch(n.body,needed)
    when Prism::ElseNode then lower_branch(n.statements,needed)
    when Prism::IfNode,Prism::UnlessNode
      plain(n.predicate)
      other = Prism::IfNode === n ? n.subsequent : n.else_clause
      arms = binary("either",lower_branch(n.statements,needed),lower_branch(other,needed))
      binary("seq",atom("opaque_effect"),arms)
    when Prism::ReturnNode
      args = n.arguments&.arguments || []
      throw :hold,"multi return" if args.size > 1
      {returning:{body:lower_branch(args.first)}}
    when Prism::TrueNode then atom("true")
    when Prism::FalseNode then atom("false")
    when Prism::StringNode then atom("string")
    when Prism::InterpolatedStringNode
      plain(n)
      binary("seq",atom("opaque_effect"),atom("string"))
    else
      plain(n)
      if Prism::CallNode === n && !n.receiver && !n.block && !n.safe_navigation?
        case n.name
        when :redirect_to,:redirect_back,:redirect_back_or_to,:head
          return atom(n.name.to_s)
        when :raise then return atom("raise")
        when :render
          return atom("render") if n.slice.match?(/\Arender plain: "[^"#]*"(?:, status: \d+)?\z/)
        end
      end
      throw :hold,"unknown final #{n.type}" if needed
      atom("opaque_effect")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root,prior,out,*cut = ARGV
  raise unless Bridge133.sha("#{prior}/candidate.rbs") == "ef778af1638a9c7f86a30bb18da91e549392691d0d27212215d57a6550f1027e"
  raise unless Bridge133.sha("#{prior}/actual.json") == "615675c30f77653dd40fdebf9b14c026c46ce3dac15ed3acf7dd4f3fb5e93656"
  a = JSON.parse(File.read("#{prior}/actual.json"))
  rows = Bridge133.inventory(root)
  raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
  owners = {}
  Dir.glob("#{root}/app/controllers/**/*.rb").sort.each do |file|
    Prism.parse_file(file).value.statements.body.grep(Prism::ClassNode).each do |d|
      next unless d.superclass&.slice&.end_with?("Controller") && d.body
      vis = "public"
      d.body.body.each do |m|
        if Prism::CallNode === m && !m.receiver && %i[private public protected].include?(m.name)
          vis = m.arguments ? "unknown" : m.name.to_s
        elsif Prism::DefNode === m && !m.receiver && %w[public private].include?(vis)
          owners[[file.delete_prefix("#{root}/"),m.location.start_offset]] = vis
        end
      end
    end
  end
  counts = rows.map { _1[:key] }.tally
  plans,held = [],[]
  rows.each do |r|
    i = r[:slots].last[:index]
    next unless r[:path].start_with?("app/controllers/") && !a[i].last
    vis = owners[[r[:path],r[:site][1]]]
    reason = catch(:hold) do
      throw :hold,"shape" unless r[:params].empty? && vis && counts[r[:key]] == 1 && r[:key].last != "initialize"
      body = BranchFlow.lower_branch(r[:node].body)
      plans << {index:i,id:a[i].first,key:r[:key],vis:vis,source:r[:node].slice,
        ir:{scoped:{key:"controller_dispatch",body:body}}}
      nil
    end
    held << [i,reason] if reason
  end
  Dir.mkdir(out)
  input = "#{out}/ir.json"
  File.write(input,JSON.generate(plans.map { _1[:ir] }))
  rule = "#{__dir__}/Exits.lean"
  log,ok = Open3.capture2("lean","--run",rule,input,*cut)
  raise log unless ok.success?
  results = JSON.parse(log.lines.last)
  raise unless results.size == plans.size
  fragment = +""
  plans.zip(results).each do |p,ts|
    next unless ts
    raise if (ts & %w[ignored discarded]).any?
    name,_,method = p[:key]
    decl = "class #{name}\n  #{p[:vis]=="private" ? "private " : ""}def #{method}: () -> (#{ts.join(" | ")})\nend\n"
    d = RBS::Parser.parse_signature(decl).last.first
    m = d.members.first
    t = m.overloads.first.method_type.type.return_type.to_s
    raise unless t == ts.join(" | ") && [d.name.to_s,m.kind.to_s,m.name.to_s] == p[:key] && (m.visibility || :public).to_s == p[:vis]
    a[p[:index]][1] = t
    fragment << decl
  end
  text = File.read("#{prior}/candidate.rbs")+fragment
  RBS::Parser.parse_signature(text)
  stats = rows.map do |r|
    n = r[:slots].count { a[_1[:index]].last }
    n.zero? ? :none : n == r[:slots].size ? :full : :partial
  end.tally
  stats.merge!(derived:a.count(&:last),total:a.size,verified:[])
  File.write("#{out}/actual.json",JSON.generate(a))
  File.write("#{out}/candidate.rbs",text)
  File.write("#{out}/branch.json",JSON.pretty_generate({stats:stats,cut:cut,checker:Bridge133.sha(rule),
    plans:plans,held:held,results:results,audit:log}))
  p stats,results.tally
end
