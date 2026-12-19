# frozen_string_literal: true
require_relative "bridge133"
require_relative "data_owner"
require "open3"

root,prior,out,*flags = ARGV
raise unless flags.empty? || flags == ["repair"]
rows = Bridge133.inventory(root)
DataOwner.bind(root,rows)
events = {}
visit = lambda do |stmts,owner,path|
  marks = []
  current = []
  stmts.each do |n|
    case n
    when Prism::ModuleNode,Prism::ClassNode
      name = n.constant_path.slice
      visit.call(n.body&.body || [],name.start_with?("::") ? name : "#{owner}::#{name}",path)
    when Prism::ConstantWriteNode
      value = n.value
      if Prism::CallNode === value && value.receiver&.slice == "Data" && value.name == :define
        visit.call(value.block.body.body,"#{owner}::#{n.name}",path)
      end
    when Prism::CallNode
      next if n.receiver
      case n.name
      when :private,:public,:protected
        raise n.slice if n.arguments || n.block
        marks << n.name.to_s
      when :private_class_method,:module_function
        side = n.name == :private_class_method ? "singleton" : "instance"
        n.arguments.arguments.each do |arg|
          raise unless Prism::SymbolNode === arg
          k = [owner,side,arg.unescaped]
          raise k.inspect unless current.include?(k)
          events.fetch(k).first[:suffix] << "private"
        end
      end
    when Prism::DefNode
      raise unless !n.receiver || Prism::SelfNode === n.receiver
      k = [owner,n.receiver ? "singleton" : "instance",n.name.to_s]
      current << k
      (events[k] ||= []) << {marks:marks.dup,suffix:[],path:path,offset:n.location.start_offset}
    end
  end
end
Dir.glob("app/**/*.rb",base:root).sort.each do |file|
  ast = Prism.parse_file("#{root}/#{file}")
  raise file unless ast.success?
  visit.call(ast.value.statements.body,"",file)
end
text = File.read("#{prior}/candidate.rbs")
records = []
RBS::Parser.parse_signature(text).last.each do |d|
  next if RBS::AST::Declarations::Interface === d
  d.members.each do |m|
    k = [d.name.to_s,m.kind.to_s,m.name.to_s]
    found = rows.select { _1[:key] == k }
    raise k.inspect unless found.one? && events[k]&.one?
    e = events[k].first
    raise k.inspect unless [e[:path],e[:offset]] == [found.first[:path],found.first[:site][1]]
    records << e.merge(key:k,line:m.location.start_line,actual:(m.visibility || :public).to_s,
      singleton:k[1]=="singleton",init:k[2]=="initialize")
  end
end
Dir.mkdir(out)
rule = "#{__dir__}/AccessFlow.lean"
def run_check(rule,out,rows,report)
  input = "#{out}/access.json"
  File.write(input,JSON.generate(rows))
  log,ok = Open3.capture2e("lean","--run",rule,input,*report)
  raise log unless ok.success?
  JSON.parse(log.lines.last)
end
expected = run_check(rule,out,records,flags)
lines = text.lines
changed = []
records.zip(expected).each do |record,vis|
  next if record[:actual] == vis
  raise record.inspect unless flags == ["repair"] && vis == "private" && record[:actual] == "public"
  i = record[:line]-1
  raise unless lines[i].sub!(/^(\s*)def /,'\1private def ')
  changed << record[:key]
end
fixed = lines.join
visibility = RBS::Parser.parse_signature(fixed).last.flat_map do |d|
  next [] if RBS::AST::Declarations::Interface === d
  d.members.map { |m| [[d.name.to_s,m.kind.to_s,m.name.to_s],(m.visibility || :public).to_s] }
end
raise unless visibility.map(&:first) == records.map { _1[:key] }
visibility.zip(records).each { |(_,v),r| r[:actual] = v }
raise unless run_check(rule,out,records,[]) == expected
File.write("#{out}/candidate.rbs",fixed)
File.write("#{out}/actual.json",File.read("#{prior}/actual.json"))
audit = {members:records.size,changed:changed,counts:expected.tally,
  input:Bridge133.sha("#{prior}/candidate.rbs"),output:Bridge133.sha("#{out}/candidate.rbs"),
  rule:Bridge133.sha(rule)}
File.write("#{out}/access-report.json",JSON.generate(audit))
p audit
