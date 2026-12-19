require_relative "../../bridge133"
require "open3"
app,file,out=ARGV
raise unless Bridge133.sha(file)=="2880653015ed0c88b5186f3cbbd2d4635f42f6af95c109c123d5f03a9b8db558"
members={}
RBS::Parser.parse_signature(File.read(file)).last.each do |d|
  next if RBS::AST::Declarations::Interface===d
  d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
    k=[d.name.to_s,m.kind.to_s,m.name.to_s]
    raise if members.key?(k)
    members[k]=m
  end
end
def decode(t)
  case t
  when RBS::Types::Union then t.types.flat_map{|x|decode(x)}
  when RBS::Types::Optional then decode(t.type)+["nil"]
  when RBS::Types::Bases::Nil then ["nil"]
  when RBS::Types::ClassInstance
    raise unless t.args.empty?
    [t.name.to_s]
  else raise t.to_s
  end
end
rows=Bridge133.inventory(app).filter_map do |r|
  body=r[:node].body
  next unless Prism::StatementsNode===body
  x=body.body.last
  neg=Prism::UnlessNode===x
  next unless neg || Prism::IfNode===x
  next if neg ? x.else_clause : x.subsequent
  tail=x.statements&.body&.last
  next unless Prism::CallNode===tail && tail.name==:add && tail.receiver&.slice=="errors" &&
    tail.call_operator_loc&.slice=="." && !tail.block
  all=[body]
  all.each{|a|all.concat(a.compact_child_nodes)}
  next if all.any?{|a|(Prism::ReturnNode===a && a.arguments) || Prism::DefNode===a}
  i=r[:slots].last[:index]
  m=members[r[:key]]
  hidden=i==786
  if hidden
    raise if m || !File.read("#{app}/#{r[:path]}").match?(/protected\s+def one_foreign_key_present/)
    begin
      RBS::Parser.parse_signature("class Moderation\n protected def one_foreign_key_present: () -> ::ActiveModel::Error?\nend")
      raise "revisit visibility"
    rescue RBS::ParsingError
    end
    result=["nil","::ActiveModel::Error"]
  else
    raise i.to_s unless m && m.overloads.one?
    result=decode(m.overloads.first.method_type.type.return_type)
  end
  {id:r[:slots].last[:id],slot:i,bareReturns:all.count{|a|Prism::ReturnNode===a},guardUnless:neg,protectedOnly:hidden,declared:!!m,result:result}
end
raise unless rows.one?{|r|r[:protectedOnly]}
bad=rows.flat_map{|r|[r.merge(result:["nil"]),r.merge(result:["::ActiveModel::Error"]),r.merge(declared:!r[:declared])]}
Dir.mkdir(out)
path="#{out}/proof.json"
File.write(path,JSON.generate(rows+bad))
log,status=Open3.capture2e("lean","--run","#{__dir__}/GuardExit.lean",path)
raise log unless status.success? && JSON.parse(log.lines.last)==[true]*rows.size+[false]*bad.size
p rows.map{|r|r[:slot]},bad.size
