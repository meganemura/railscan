require "rbs"
require "json"
require "digest"
root,index,out=ARGV
data=JSON.parse(File.read(index))
known=data.fetch("methods").select { _1["result"] }.map { _1["key"] }
found=Hash.new { |h,k| h[k]=[] }
data["signatures"].each do |path,sha|
  src=File.read("#{root}/#{path}")
  raise path unless Digest::SHA256.hexdigest(src)==sha
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      key=[decl.name.to_s,m.kind==:singleton,m.name.to_s]
      next unless known.include?(key)
      found[key] << [path,m.overloads.map { _1.method_type.type.return_type.location.source }]
    end
  end
end
rows=known.map do |k|
  results=found[k]
  status=if results.size!=1 || results.first.last.size!=1
    "not unique"
  elsif results.first.last.first=="untyped"
    "untyped"
  elsif results.first.last.first.match?(/\buntyped\b/)
    "nested"
  else
    "no explicit untyped"
  end
  {key:k,results:,status:}
end
File.write(out,JSON.pretty_generate(rows))
p rows.map { _1[:status] }.tally
