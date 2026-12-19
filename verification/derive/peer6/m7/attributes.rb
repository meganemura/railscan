require_relative "mint_replay"
require "open3"
require "rubygems/package"
require "zlib"
require "stringio"
root,tgz,prior,out=ARGV
base=pin(prior,"37a436cd64d45d9246090eecae9831bca9f186ad2e6522f30cf563bdbd7516b7").lines
raw=pin(tgz,"f487800626dbe44ce2ef7fc7e16cb7148ab5a082a524b5384e71d56510da204d")
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
hits=[]
Dir.glob("#{root}/app/**/*.rb").sort.each do |file|
  ast=Prism.parse_file(file)
  raise file unless ast.success?
  nodes=[ast.value]
  until nodes.empty?
    n=nodes.pop
    nodes.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && n.receiver&.slice=="FirstRun" && n.name==:create!
    hits<<[file.delete_prefix("#{root}/"),n.slice]
  end
end
raise unless hits==[["app/controllers/first_runs_controller.rb","FirstRun.create!(user_params)"]]
Dir.mkdir(out)
sources={}
Gem::Package::TarReader.new(Zlib::GzipReader.new(StringIO.new(raw))) do |tar|
  tar.each{|e|sources[e.full_name.delete_prefix("sig/sigfactory/")]=e.read.force_encoding("UTF-8") if e.file?}
end
raise unless sources.key?("action_controller/parameters.rbs")
def lookup(src,owner,name,kind,visibility)
  decl=RBS::Parser.parse_signature(src).last.select{|d|d.name.to_s==owner}
  raise owner unless decl.one?
  ms=decl.first.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.name.to_s==name && m.kind==kind}
  raise name unless ms.one? && !ms.first.overloading? && ms.first.visibility==visibility
  ms.first.overloads.map(&:method_type)
end
def file_for(o)
  o.delete_prefix("::").gsub(/([a-z])([A-Z])/,'\1_\2').downcase+".rbs"
end
targets=[["::Book","new"],["::User","create!"],["::Page","new"],["::Picture","new"],["::Section","new"],["::User","new"]]
params="::ActionController::Parameters"
checks=[]
[:five,:six].each do |arm|
  dir="#{out}/#{arm}"
  Dir.mkdir(dir)
  targets.take(arm==:five ? 5 : 6).group_by(&:first).each do |o,pairs|
    file=file_for(o)
    src=sources.fetch(file)
    edits=pairs.map do |_,name|
      old=lookup(src,o,name,:singleton,nil)
      tail=old.last
      marker="(::Hash[::String, untyped] attributes)"
      raise name unless tail.location.source.start_with?(marker)
      added=tail.location.source.sub(marker,"(#{params} attributes)")
      parsed=RBS::Parser.parse_method_type(added)
      raise unless parsed.block==tail.block && parsed.type.return_type==tail.type.return_type
      [tail.location.end_pos,name,old,added]
    end
    text=src.dup
    edits.sort.reverse_each{|pos,_,_,added|text.insert(pos,"\n    | #{added}")}
    File.write("#{dir}/#{file}",text)
    edits.each do |_,name,old,added|
      after=lookup(File.read("#{dir}/#{file}"),o,name,:singleton,nil)
      raise unless after==old+[RBS::Parser.parse_method_type(added)]
      checks<<{owner:o,name:name,before:old.map{|m|m.location.source},after:after.map{|m|m.location.source},expected:added}
    end
  end
  slots=base.dup
  ids=[197,329,797,812,863,941]
  if arm==:six
    ids<<325
    raise unless slots[324].end_with?("\tuser_params\tuntyped\n")
    slots[324]=slots[324].sub(/untyped$/,params)
  end
  ids.each do |id|
    owner,s,name,key,ty=slots[id-1].chomp.split("\t")
    raise unless ty==params
    kind,vis=id==325 ? [:singleton,nil] : [:instance,:private]
    file=file_for(owner)
    src=sources.fetch(file)
    methods=lookup(src,owner,name,kind,vis)
    raise unless methods.one?
    m=methods.first
    node=id==325 ? m.type.required_positionals.first.type : m.type.return_type
    raise unless node.to_s=="untyped"
    text=src.dup
    text[node.location.start_pos...node.location.end_pos]=params
    File.write("#{dir}/#{file}",text)
    checked=lookup(File.read("#{dir}/#{file}"),owner,name,kind,vis)
    expect=m.location.source.sub("untyped user_params","#{params} user_params")
    expect=expect.sub(/-> untyped$/,"-> #{params}") unless id==325
    raise unless checked==[RBS::Parser.parse_method_type(expect)]
  end
  File.write("#{dir}/all.tsv",slots.join)
end
bad=checks.first(3).map{|row|row.merge(after:row[:after].dup)}
bad[0][:after].pop
bad[1][:after].reverse!
bad[2][:after][-1]=bad[2][:expected].sub(/ -> .+$/," -> nil")
File.write("#{out}/checks.json",JSON.pretty_generate(checks+bad))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Attributes.lean"),"#{out}/checks.json")
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*11+[false]*3
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,hits:hits,requires:["all normal parameter submissions simulate hash assignment with same block, context and result","six helper contracts, closed first-run dispatch and Parameters.merge preserves kind","RBS parser and source offsets"]}))
puts log
__END__
5a044269c7840294e382478d4101b4f5fa48695c6ad924fc3fb5b3d29d8d7055  app/controllers/first_runs_controller.rb
cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba  app/controllers/books_controller.rb
2e7b5ea90a604ea74fb213e6e0519f9a7679379f231b9db8c19e53c311d094be  app/controllers/users_controller.rb
e46d0cbb0ac6a7dcee2547288eb2c41d2b8d651ca4390eb6298caf07eafef1c2  app/controllers/pages_controller.rb
2e589f689277e251406d2aa85d82da6923553a55134215e61d7fefadfdddee35  app/controllers/pictures_controller.rb
cb341299b15695b455670998da1228c02a0044eb6e345b4edf2c97e786e74dd8  app/controllers/sections_controller.rb
187ccb11baba60cad7308244149a2a44696f9b75da4a6dc199bd7c39831e9944  app/models/first_run.rb
