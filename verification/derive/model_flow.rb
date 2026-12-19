# frozen_string_literal: true
require_relative "branch_flow"
require_relative "outcomes"
require "active_support/inflector"

class ModelFlow
  include BranchFlow
  attr_reader :facts
  def initialize(table,cols,short_id)
    @table,@cols,@short_id = table,cols,short_id
    @facts = []
  end

  def lower_branch(n,needed=true)
    if needed && Prism::CallNode === n && !n.block && !n.safe_navigation?
      plain(n)
      if n.name == :add && n.receiver&.slice == "errors" && n.arguments
        @facts << ["error",n.location.start_offset,n.slice]
        return atom("ActiveModel.Errors.add")
      end
      if n.slice == "self.short_id = ShortId.new(self.class).generate" && @short_id
        @facts << ["producer",848,n.slice]
        return binary("write",{invoke:{key:"ShortId.generate",body:atom("string")}},atom("writer"))
      end
      if !n.receiver && !n.arguments
        name = n.name.to_s
        column = @cols[name.delete_suffix("?")]
        if column
          @facts << ["column",@table,column,name]
          if name.end_with?("?")
            return atom("AR.predicate")
          elsif column.match?(/^    t\.(string|text) /)
            # A NOT NULL constraint alone says nothing about a new object.
            return binary("either",atom("AR.string"),atom("nil"))
          end
        end
      end
    end
    super
  end
end

root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "aa0633cf415079f7546e99168b111c66a6cf5ffbfc0d5fabdc70086e7dc0bc1e"
raise unless Bridge133.sha("#{prior}/actual.json") == "5687411eeab1a960f9485cea3841ed2b8e9111d171a2abacfe93a3671dce62c3"
schema = File.binread("#{root}/db/schema.rb")
raise unless Digest::SHA256.hexdigest(schema) == "4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
meta = Outcomes.metadata(root)
counts = rows.map { _1[:key] }.tally
plans = []
rows.each do |r|
  owner,side,name = r[:key]
  i = r[:slots].last[:index]
  next unless r[:path].start_with?("app/models/") && side=="instance" && r[:params].empty? &&
    name != "initialize" && !a[i].last && counts[r[:key]]==1
  kind,vis,record = meta[[r[:path],r[:site][1]]]
  next unless record && kind=="class"
  table = ActiveSupport::Inflector.tableize(owner.delete_prefix("::"))
  tables = schema.scan(/^  create_table "#{Regexp.escape(table)}".*?^  end$/m)
  next unless tables.one?
  columns = {}
  tables.first.lines.each do |line|
    if line =~ /^    t\.\w+ "(\w+)"/
      key = Regexp.last_match(1)
      columns[key]=line.strip.prepend("    ") unless counts.key?([owner,"instance",key]) || counts.key?([owner,"instance",key+"?"])
    end
  end
  flow = ModelFlow.new(table,columns,a.fetch(848).last == "::String")
  catch(:hold) do
    body = flow.lower_branch(r[:node].body)
    next if flow.facts.empty?
    plans << {key:r[:key],vis:vis,index:i,id:a[i].first,source:r[:node].slice,facts:flow.facts,
      ir:{scoped:{key:"model_dispatch",body:body}}}
  end
end
Dir.mkdir(out)
file = "#{out}/ir.json"
File.write(file,JSON.generate(plans.map { _1[:ir] }))
rule = "#{__dir__}/Exits.lean"
log,ok = Open3.capture2("lean","--run",rule,file,*cut)
raise log unless ok.success?
results = JSON.parse(log.lines.last)
raise unless plans.size == results.size
fragment = +""
plans.zip(results).each do |p,ts|
  next unless ts
  owner,_,method = p[:key]
  decl = "class #{owner}\n  #{p[:vis]==:private ? "private " : ""}def #{method}: () -> (#{ts.join(" | ")})\nend\n"
  d = RBS::Parser.parse_signature(decl).last.first
  m = d.members.first
  t = m.overloads.first.method_type.type.return_type.to_s
  raise unless t == ts.join(" | ") && [d.name.to_s,m.kind.to_s,m.name.to_s] == p[:key] && (m.visibility || :public) == p[:vis]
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
File.write("#{out}/models.json",JSON.pretty_generate({stats:stats,plans:plans,cut:cut,results:results,
  schema:Digest::SHA256.hexdigest(schema),rule:Bridge133.sha(rule),audit:log}))
p stats,results.tally
