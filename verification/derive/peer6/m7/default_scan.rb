require_relative "origin_index"
app,projection,out=ARGV
rows=JSON.parse(File.read("#{projection}/decoded.json"))
raise unless rows.size==943 && rows.map{|r|r["key"]}.uniq.size==943
by=rows.to_h{|r|[r["key"],r]}
defaults=[]
Dir.chdir(app) do
  Dir["app/**/*.rb"].sort.each do |file|
    ast=Prism.parse_file(file)
    raise unless ast.success?
    OriginIndex.index(ast.value).each do |span,(*key,node)|
      params=node.parameters
      next unless params
      (params.optionals+params.keywords.grep(Prism::OptionalKeywordParameterNode)).each do |arg|
        k=key+[arg.name.to_s]
        row=by[k]
        defaults<<[file,span,k,arg.value.type,arg.value.slice,row&.values_at("line","type")]
      end
    end
  end
end
require "rbs"
def covers_default(t,kind)
  case t
  when RBS::Types::Optional then kind==:nil_node || covers_default(t.type,kind)
  when RBS::Types::Union then t.types.any?{|x|covers_default(x,kind)}
  when RBS::Types::Bases::Nil then kind==:nil_node
  when RBS::Types::Bases::Bool then [:true_node,:false_node].include?(kind)
  when RBS::Types::ClassInstance
    {array_node:"::Array",hash_node:"::Hash"}[kind]==t.name.to_s
  else false
  end
end
report=defaults.map do |entry|
  file,span,key,kind,src,slot=entry
  raise if [:array_node,:hash_node].include?(kind) && !%w[[] {}].include?(src)
  status=if !slot
    :unmapped
  elsif [:call_node,:constant_path_node].include?(kind)
    :needs_contract
  elsif covers_default(RBS::Parser.parse_type(slot.last),kind)
    :literal_at_entry
  else
    :separate_bound
  end
  [entry,status,Digest::SHA256.file(File.join(app,file)).hexdigest]
end
raise unless defaults.size==44 && defaults.map{|d|d.last.first}.uniq.size==44
raise unless report.select{|_,s|s==:separate_bound}.map{|e,*|e.last.first}==[651]
p report.map{|_,s|s}.tally
File.write(out,JSON.pretty_generate(report))
