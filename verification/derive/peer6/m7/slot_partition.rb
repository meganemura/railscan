require_relative "forward_catalog"
ledger,tails,guard,jobs,candidate,out=ARGV
a=JSON.parse(pin(ledger,"05769bf5cf810a38b226e14db3a5be490ed8f3c99f1a69f5c4ce630a3abf4863"))
init=JSON.parse(pin(tails,"c0289d6c8ed732bcf419a967e0bcb29cb2b6e8d8b431c230b940aaf7037163c1"))
validation=JSON.parse(pin(guard,"7c8e5455e80282257b9f728970c3478cb27e029595a315934339da78a3fbe0a9")).take(14)
poly=pin(jobs,"7ad0aca52e70a9c4e09196c61f51281c4db615373553782ab1a24dfca8460bde")
base=pin(candidate,"bfeadf5ec61f4a3844228b20043979b64c9ac801cff5c0c1385e6cb1148ab3f2")
def methods(src)
  RBS::Parser.parse_signature(src).last.flat_map do |d|
    next [] unless d.respond_to?(:members)
    d.members.grep(RBS::AST::Members::MethodDefinition).map { |m| [[d.name.to_s,m.kind.to_s,m.name.to_s],m] }
  end.group_by(&:first)
end
def single(index,key)
  rows=index.fetch(key)
  raise unless rows.one? && rows.first.last.overloads.one?
  rows.first.last
end
decls=methods(base)
jobs_by_key=methods(poly)
raise unless a.size==1143 && a.map(&:first).uniq.size==1143
report=a.each_with_index.map do |(key,ty),i|
  name,path,digest,span,offset=JSON.parse(key)
  raise path unless Digest::SHA256.file("verification/targets/lobsters/#{path}").hexdigest==digest
  kind,value=case i
  when 977
    raise if decls.key?(name)
    ["withdrawn",nil]
  when 399,426,443
    m=single(jobs_by_key,name).overloads.first.method_type
    after,result=a.fetch(i+1)
    raise unless !ty && offset==0 && JSON.parse(after)==[name,path,digest,span,1]
    raise unless m.type_params.map(&:name)==[:A] && m.type.rest_positionals.type.to_s=="A"
    raise unless m.type.return_type.to_s==RBS::Parser.parse_type(result).to_s
    ["universal",m.to_s]
  when 786
    row=validation.select { |r| r["id"]==key && r["slot"]==i }
    raise unless !ty && row.one? && row.first["protectedOnly"] && !decls.key?(name)
    ["protected",row.first.fetch("result")]
  when 554,567,602,825,847,851,976
    row=init.select { |r| r["key"]==key && r["slot"]==i }
    m=single(decls,name)
    raise unless !ty && row.one? && m.visibility==:private && m.overloads.first.method_type.type.return_type.to_s=="void"
    ["direct",row.first.fetch("result")]
  else
    raise unless ty
    ["ledger",i==948 ? single(decls,name).overloads.first.method_type.type.return_type.to_s : ty]
  end
  [key,kind,value]
end
p report.map { |r| r[1] }.tally
groups=report.group_by { |k,*| JSON.parse(k).take(4) }
raise unless groups.size==769
[%w[ledger],%w[ledger direct protected],%w[ledger direct protected universal]].each do |classes|
  p groups.values.map { |g|
    n=g.count { |_,c,_| classes.include?(c) }
    n==0 ? :missing : n==g.size ? :full : :partial
  }.tally
end
File.write(out,JSON.generate(report))
checker=File.join(__dir__,"SlotPartition.lean")
raise unless system("lean","--run",checker,out)
[399,554,786,977].each do |i|
  bad=report.map(&:dup)
  bad[i][1]="ledger"
  File.write("#{out}.negative",JSON.generate(bad))
  log,status=Open3.capture2e("lean","--run",checker,"#{out}.negative")
  raise unless !status.success? && log.include?("slot mismatch")
end
