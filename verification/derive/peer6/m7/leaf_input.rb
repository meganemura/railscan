require_relative "forward_catalog"
app,base,out,core=ARGV
inventory=JSON.parse(pin("#{base}/inventory.json","b6e23bbb52138fa34f16664b8afdf99bc61dab42eed05261e12aa147f036e2a1")).first
b,map=builder(base)
rows=DATA.map do |line|
  sha,owner=line.split
  path="app/controllers/#{owner.downcase}s_controller.rb"
  src=pin("#{app}/#{path}",sha)
  matches=inventory.select{|key,_|key.first==path && key.last==owner}
  raise unless matches.one? && src.lines[matches.first.first[1]-1].strip=="#{owner}.new leafable_params"
  allowed=src[/\.permit\(([^)]+)\)/,1].split(", ").map{|s|s.delete_prefix(":")}
  uploaded=src.include?("uploaded_files_only") ? ["image"] : []
  defaults=src.include?("with_defaults(body: default_body)") ? ["nil","::String"].map{|t|{key:"body",atom:t}} : []
  c=b.build_instance(map.fetch("::#{owner}sController")).methods.fetch(:leafable_params)
  raise unless c.method_types.map{|t|t.type.return_type.to_s}==["::ActionController::Parameters"]
  types=b.build_singleton(map.fetch("::"+owner)).methods.fetch(:new).method_types
  raise unless types.one?{|m|m.type.required_positionals.first&.type&.to_s=="::ActionController::Parameters" &&
    m.type.return_type.to_s=="::#{owner} & ::#{owner}::_Unsaved"}
  fields=allowed.map do |name|
    k=owner=="Page" ? "::ActionText::Markdown" : "::"+owner
    method=owner=="Page" ? :content= : (name+"=").to_sym
    m=b.build_instance(map.fetch(k)).methods.fetch(method)
    raise unless m.accessibility==:public && m.method_types.one?
    ty=m.method_types.first.type.required_positionals.fetch(0).type
    {key:name,atoms:RBS::Types::Optional===ty ? [ty.type.to_s,"nil"] : [ty.to_s]}
  end
  {id:matches.first.first,fields:fields,permit:allowed,uploads:uploaded,defaults:defaults}
end
bad=rows.map{|r|r.merge(fields:r[:fields].drop(1))}
bad<<rows[1].merge(uploads:[])
bad<<rows[2].merge(defaults:[{key:"body",atom:"::Integer"}])
Dir.mkdir(out)
file="#{out}/rows.json"
File.write(file,JSON.generate(rows+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/LeafInput.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*3+[false]*5
__END__
e46d0cbb0ac6a7dcee2547288eb2c41d2b8d651ca4390eb6298caf07eafef1c2 Page
2e589f689277e251406d2aa85d82da6923553a55134215e61d7fefadfdddee35 Picture
cb341299b15695b455670998da1228c02a0044eb6e345b4edf2c97e786e74dd8 Section
