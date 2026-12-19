require "json"
require "rbs"
require "digest"
dir,steep,scarp,out=ARGV
def groups(path)
  JSON.parse(File.read(path)).fetch("files").flat_map do |file|
    next [] unless file["kind"]=="ruby"
    file.fetch("calls").map { |c| [file["path"], c] }
  end.group_by { |path,c| [path,*c.values_at("start","end","method_name")] }
end
left,right=groups(steep),groups(scarp)
rows=[]
stats=Hash.new(0)
right.each do |key,group|
  stats[:calls]+=group.size
  unless group.one? && left[key]&.one?
    stats[:unpaired]+=group.size
    next
  end
  a,b=left[key].first.last,group.first.last
  next unless b["kind"]=="typed" && b["return_type"]!="untyped"
  stats[:typed]+=1
  unknown=(b["arguments"]||[]).each_index.select { b["arguments"][_1]["type"]=="untyped" }
  stats[:unknown_positional]+=1 unless unknown.empty?
  if ENV["INCLUDE_KEYS"]
    keys=b.fetch("keywords",{}).select { |_,t| t.to_s.match?(/\buntyped\b/) }.keys
    splats=b.fetch("keyword_splats",[]).grep(/\buntyped\b/)
    stats[:unknown_keywords]+=1 unless keys.empty? && splats.empty?
    unknown += keys.map { "keyword:#{_1}" }
    unknown << "keyword_splat" unless splats.empty?
  end
  next if unknown.empty?
  stats[:selected]+=1
  unless a.values_at("kind","method_decls","return_type")==b.values_at("kind","method_decls","return_type") && b["method_decls"]&.one?
    stats[:ambiguous]+=1
    next
  end
  rows << {key:,decl:b["method_decls"].first,result:b["return_type"],unknown:,argc:Array(b["arguments"]).size,
           args:b["arguments"],signatures:[]}
end
index=rows.group_by { _1[:decl] }
Dir["#{dir}/**/*.rbs"].sort.each do |path|
  src=File.read(path)
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      key=decl.name.to_s+(m.kind==:singleton ? "." : "#")+m.name.to_s
      next unless index.key?(key)
      index[key].each do |r|
        types=m.overloads.map do |o|
          fn=o.method_type.type
          next unless RBS::Types::Function === fn
          min=fn.required_positionals.size+fn.trailing_positionals.size
          next if r[:argc]<min || (!fn.rest_positionals && r[:argc]>min+fn.optional_positionals.size)
          fn.return_type.to_s
        end.compact
        r[:signatures] << [path.delete_prefix(dir+"/"),Digest::SHA256.hexdigest(src),m.location.start_line,types]
      end
    end
  end
end
rows.each do |r|
  types=r[:signatures].flat_map(&:last).uniq
  stats[r[:status]=types.empty? ? :unresolved : types.one? ? :single_result : :review]+=1
end
File.write(out,JSON.pretty_generate({stats:,rows:,inputs:[steep,scarp].map{Digest::SHA256.file(_1).hexdigest},
  limit:"Scarp bare positional unknown or optional unknown keyword values, unique matched spans; generated declarations only, arity filter ignores keywords and blocks. Not proof of mismatch."}))
p stats
p rows.select { _1[:status]==:review }.map { _1[:decl] }.tally
