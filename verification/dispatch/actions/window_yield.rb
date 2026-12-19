require "rbs"
require "json"
require "digest"
require "fileutils"

prior,methods,input,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
proof=JSON.parse(File.read(input))
raise unless data["boot"]==proof["boot"]
plans=[]
proof.fetch("plans").group_by { _1["change"].first.first }.each do |owner,group|
  active=group.select { proof.fetch("changes").include?(_1.fetch("change")) }
  iter=active.find { _1["change"]==[[owner,false,"each"],nil,"::Integer"] }
  read=active.find { _1["change"].first.last=="[]" && !_1["change"][1] }
  next unless iter && read && iter["evidence"]==read["evidence"] && iter["route"]==read["route"]
  ids=(iter["ids"]+read["ids"]+["yield:self_index"]).uniq
  next if ids.include?(ENV["REVOKE"])
  plans << {owner:,arg:read["change"].last,ids:,yield_site:iter["evidence"]["yield_site"],
    normal:"Integer",nonlocal:"break value at caller",missing:"LocalJumpError if positive, zero returns 0"}
end
FileUtils.cp_r(prior,out)
seen=[]
data["signatures"].each do |file,sha|
  src=File.read("#{prior}/#{file}")
  raise unless Digest::SHA256.hexdigest(src)==sha
  next unless plans.any? { src.include?(_1[:owner]) }
  edits=[]
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    plan=plans.find { _1[:owner]==decl.name.to_s }
    next unless plan
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      next unless m.kind==:instance && m.name==:each
      raise unless m.overloads.one?
      loc=m.overloads.first.method_type.location
      raise loc.source unless loc.source=="() ?{ (?) -> untyped } -> ::Integer"
      edits << [loc.start_pos,loc.end_pos,"() ?{ (#{plan[:arg]}) -> void } -> ::Integer"]
      seen << plan
    end
  end
  next if edits.empty?
  edits.sort.reverse_each { |a,b,t| src[a...b]=t }
  RBS::Parser.parse_signature(src)
  File.write("#{out}/#{file}",src)
  data["signatures"][file]=Digest::SHA256.hexdigest(src)
end
raise unless seen.size==plans.size && seen.uniq.size==plans.size
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,verified:false,rename:false,boot:data["boot"],
  input:Digest::SHA256.file(input).hexdigest,assumptions:proof["assumptions"]}))
p plans.map { _1.values_at(:owner,:arg) }
