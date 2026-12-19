require "open3"
require_relative "mint_replay"
require "rubygems/package"
require "stringio"
require "zlib"
require "fileutils"
tgz,original,arm,request,out=ARGV
def inventory(path,digest)
  lines=pin(path,digest).lines(chomp:true).drop(1)
  rows=lines.map{|l|*k,t=l.split("\t");[k,t]}.to_h
  raise unless lines.size==943 && rows.size==943
  rows
end
old=inventory(original,"9ea193f98508bc21613b3682b50170ed74f822df90184ed89b7bac309efdb0d4")
target=inventory("#{arm}/all.tsv","37a436cd64d45d9246090eecae9831bca9f186ad2e6522f30cf563bdbd7516b7")
target=inventory(ARGV[7],"904a1e8fbb5d9ad534eea0ea6b094a0357b0d07593d430bca6a6517028e5788c") if ARGV[7]
target=inventory(ARGV[8],"bbb68dae41bb3f71a33d26ad48fdaa558acc436a5702497d4eff73dd6c3f3d1b") if ARGV[8]
target=inventory(ARGV[9],"637350205f4ba550677255316d96054cb30af20b51e446ed59f79965664ea8b8") if ARGV[9]
target=inventory(ARGV[10],"a4e4978f0068cdd1d76095e7ef968f363e6f417defcbc5a1ef2eb9f392dff43e") if ARGV[10]
target=inventory(ARGV[11],"4b54d8f272dc49c14844177709bb6f172be231435c1926042eca1c20193115ae") if ARGV[11]
target=inventory(ARGV[12],"84ff7f5061f4176b4226494c047863515bf3c16ee83674ac0281c6024576964a") if ARGV[12]
if ARGV[13]
  cut=File.basename(ARGV[13])=="coerce.tsv"
  target=inventory(ARGV[13],cut ? "274be39f1ef90b078c9acd6e983f8db4ea3572e71e626a623e1184e5fd14c699" : "031ab14202afa71ba8bfd18bc6875b8e19353ab7f7ca0998a90dc26f1a7937f1")
end
if ARGV[14]
  raise if cut
  target=inventory(ARGV[14],"3ac63283126dac538fd2fcd92cb77817c61af056f750ccdc3d93c2fd60c7e5c1")
end
if ARGV[15]
  raise unless ARGV[14] && [17,18].include?(ARGV.length)
  target=inventory(ARGV[17],"912572c32e74766e8b577e7b8665fb4b3bbcd67bb2e633007c8418df8de4fa74") if ARGV[17]
  ix=Integer(ARGV[16])
  raise unless (0..(ARGV[17] ? 5 : 4)).cover?(ix)
  examples=JSON.parse(pin(ARGV[15],ARGV[17] ? "ce1b5b985c062afaaa6ca92b4477db69aee9f960b718123c845d9ed3c390efe7" : "7e1b52c299996463f0493e712d68e30814e7d41b7ede88671fe26ffc00f1890f"))
  log,pass=Open3.capture2e("lean","--run",File.join(__dir__,"Saturation.lean"),ARGV[15])
  raise log unless pass.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last).fetch(ix)==true
  live=examples.fetch(ix).fetch("trace").select{|i|i<1000}.sort
  raise unless live.uniq==live && live.all?{|i|(2..944).cover?(i)}
  cut=!live.include?(590)
  target.each_with_index do |(key,ty),idx|
    raise unless ty.include?("untyped")==!examples[0]["trace"].include?(idx+2)
    next if live.include?(idx+2)
    target[key]="untyped"
  end
end
raise unless old.keys==target.keys
sources={}
archive=pin(tgz,"f487800626dbe44ce2ef7fc7e16cb7148ab5a082a524b5384e71d56510da204d")
Gem::Package::TarReader.new(Zlib::GzipReader.new(StringIO.new(archive))) do |tar|
  tar.each do |e|
    next unless e.file? && e.full_name.end_with?(".rbs")
    path=e.full_name.delete_prefix("sig/sigfactory/")
    raise path if path.start_with?("/") || path.split("/").include?("..") || sources.key?(path)
    sources[path]=e.read.force_encoding("UTF-8")
  end
end
digest=Dir.glob("#{arm}/*.rbs").sort.map{|p|"#{Digest::SHA256.file(p).hexdigest}  #{File.basename(p)}\n"}.join
raise unless Digest::SHA256.hexdigest(digest)=="64f9c727a5f96309dce41cb452af5c3f6d3f7094ca8fe11f875d0e38b8eabf8b"
Dir.glob("#{arm}/*.rbs").each do |file|
  key=File.basename(file)
  raise unless sources.key?(key)
  sources[key]=File.read(file)
end
alias_text=pin(request,"e5dd46e33171097fa0827d15dac466ce4fb35863d97e68e80b97c8df1cf65ceb").lines.first
raise if sources.values.any?{|v|v.match?(/type oauth_request_value\b/)}
sources["oauth_request_value.rbs"]=alias_text
if ARGV[9]
  raise if sources.values.any?{|v|v.match?(/type oauth_json_value\b/)} || sources.key?("oauth_json_value.rbs")
  sources["oauth_json_value.rbs"]="type oauth_json_value = nil | bool | ::String | ::Integer | ::Float | ::Array[::oauth_json_value] | ::Hash[::String, ::oauth_json_value]\n"
end
if ARGV[13]
  corrected="oauth/client_metadata_document.rbs"
  src=sources.fetch(corrected)
  raise unless src.scan(/::BigDecimal/).size==2 && src.include?("@deadline: ::BigDecimal") &&
    src.lines.one?{|l|l.include?("private def remaining_time:") && l.end_with?(" -> ::BigDecimal\n")}
  ivar=cut ? "untyped" : "::ActiveSupport::Duration?"
  sources[corrected]=src.sub("@deadline: ::BigDecimal","@deadline: #{ivar}").sub(" -> ::BigDecimal\n"," -> untyped\n")
  unless cut
    raise if sources.key?("duration_nominal.rbs")
    sources["duration_nominal.rbs"]="class ::ActiveSupport::Duration\nend\n"
  end
end
def index(sources,keys)
  map=Hash.new{|h,k|h[k]=[]}
  sources.each do |path,text|
    includes={}
    RBS::Parser.parse_signature(text).last.each do |decl|
      next unless decl.respond_to?(:members)
      owner=decl.name.to_s
      if RBS::AST::Declarations::Class===decl
        n="#{owner}::_Record"
        includes[n]=owner if decl.members.grep(RBS::AST::Members::Include).count{|m|m.name.to_s==n}==1
      elsif RBS::AST::Declarations::Interface===decl && includes.key?(owner)
        owner=includes.fetch(owner)
      end
      decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        key=[owner,(m.kind==:singleton).to_s,m.name.to_s]
        next unless keys.key?(key)
        map[key]<<[path,m]
      end
    end
  end
  map
end
def locate(index,key)
  list=index[key.take(3)]
  return :absent if list.empty?
  return :duplicate unless list.one?
  path,m=list.first
  return :overload if m.overloading? || !m.overloads.one?
  f=m.overloads.first.method_type.type
  slot=key.last
  return [path,m,f.return_type] if slot=="return"
  return :untyped_function unless f.respond_to?(:required_positionals)
  params=[*f.required_positionals,*f.optional_positionals,*f.trailing_positionals,f.rest_positionals,f.rest_keywords].compact
  matches=params.select{|p|p.name.to_s==slot}
  matches<<f.rest_positionals if slot=="*" && f.rest_positionals
  matches<<f.rest_keywords if slot=="**" && f.rest_keywords
  kw=f.required_keywords.merge(f.optional_keywords)[slot.to_sym]
  matches<<kw if kw
  return :argument unless matches.one?
  [path,m,matches.first.type]
end
groups=target.keys.group_by{|k|k.take(3)}
idx=index(sources,groups)
edits=Hash.new{|h,k|h[k]=[]}
report=[]
target.each_with_index do |(k,t),i|
  found=locate(idx,k)
  row={line:i+2,key:k,type:t}
  report<<row
  if Symbol===found
    row[:status]=found
    next
  end
  path,m,node=found
  row.merge!(path:path,before:node.to_s,visibility:m.visibility)
  row[:status]=if t=="untyped"
    :unknown
  elsif node==RBS::Parser.parse_type(t)
    :same
  elsif node.to_s=="untyped" || (node.to_s==old[k] && node.to_s.include?("untyped"))
    edits[path]<<[node.location.start_pos,node.location.end_pos,(RBS::Types::Union===RBS::Parser.parse_type(t) ? "(#{t})" : t)]
    :fill
  else
    :conflict
  end
end
p report.group_by{|r|r[:type]=="untyped"}.transform_values{|rs|rs.map{|r|r[:status]}.tally}
p report.select{|r|r[:type]!="untyped" && ![:same,:fill].include?(r[:status])}.first(3)
Dir.mkdir(out)
File.write("#{out}/report.json",JSON.pretty_generate(report))
read={}
sources.each do |path,src|
  text=src.dup
  pos=text.length
  edits[path].sort.reverse_each do |lo,hi,insert|
    raise path unless lo<hi && hi<=pos
    text[lo...hi]=insert
    pos=lo
  end
  read[path]=text
end
after=index(read,groups)
report.each do |r|
  k=r.fetch(:key)
  original=locate(idx,k)
  current=locate(after,k)
  if Symbol===original
    raise r.inspect unless current==original && r[:type]=="untyped"
    next
  end
  path,m,node=original
  p2,m2,got=current
  raise r.inspect unless path==p2 && m.visibility==m2.visibility && m.kind==m2.kind &&
    m.overloads.first.method_type.block==m2.overloads.first.method_type.block
  want=r[:type]=="untyped" ? node : RBS::Parser.parse_type(r[:type])
  raise [r,got.to_s,want.to_s].inspect unless got==want
  r[:decoded]=got.to_s
end
p [read.size,report.count{|r|r[:decoded]},report.count{|r|r[:decoded] && r[:type]!="untyped"}]
# The table stores projections. Restore the actual joint contracts before
# exporting the combined signatures; never ship the intermediate projection.
def pair_sigs(path,sha)
  RBS::Parser.parse_signature(pin(path,sha)).last.flat_map do |d|
    d.members.filter_map do |m|
      next unless m.overloads.size==2
      [[d.name.to_s,"false",m.name.to_s],m]
    end
  end.to_h
end
pairs=pair_sigs(ARGV.fetch(5),"0afca7698ed04f9a1ed2bff56df439c51fdbe4786775e37e5c606a1c554e9817").merge(
  pair_sigs(ARGV.fetch(6),"85dfcef3b20ee45b79cafa766862b3a035a48488cd538e519694065688e95ee6"))
raise unless pairs.size==3
changes=Hash.new{|h,k|h[k]=[]}
expected_branches={}
pairs.each do |key,pair|
  list=after.fetch(key)
  raise unless list.one?
  path,m=list.first
  raise unless m.visibility==pair.visibility && m.kind==pair.kind && m.overloads.one?
  mt=m.overloads.first.method_type
  variants=pair.overloads.map do |ov|
    desired=ov.method_type
    old=mt.type
    new_type=desired.type
    raise unless old.required_keywords==new_type.required_keywords && old.required_positionals.size==new_type.required_positionals.size
    subs=old.required_positionals.zip(new_type.required_positionals).map{|a,b|[a.type.location,b.type]}
    subs<<[old.return_type.location,new_type.return_type]
    text=mt.location.source.dup
    subs.reverse_each do |loc,type|
      text[(loc.start_pos-mt.location.start_pos)...(loc.end_pos-mt.location.start_pos)]=type.to_s
    end
    text
  end
  expected_branches[key]=variants.map{|v|RBS::Parser.parse_method_type(v).to_s}
  changes[path]<<[mt.location.start_pos,mt.location.end_pos,variants.join("\n    | ")]
end
changes.each do |path,subs|
  src=read.fetch(path).dup
  subs.sort.reverse_each{|lo,hi,text|src[lo...hi]=text}
  read[path]=src
end
final=index(read,groups)
groups.each_key do |key|
  list=final.fetch(key)
  raise key.inspect unless list.one?
  path,m=list.first
  prev,old_m=after.fetch(key).first
  raise unless path==prev && m.visibility==old_m.visibility && m.kind==old_m.kind
  unless pairs.key?(key)
    raise unless m==old_m
    next
  end
  expected=pairs.fetch(key).overloads
  raise unless m.overloads.size==expected.size
  m.overloads.zip(expected).each do |a,b|
    got=a.method_type
    want=b.method_type
    raise unless got.block==old_m.overloads.first.method_type.block &&
      got.type.required_positionals.map(&:type)==want.type.required_positionals.map(&:type) &&
      got.type.required_keywords==want.type.required_keywords && got.type.return_type==want.type.return_type
  end
  report.select{|r|r[:key].take(3)==key}.each{|r|r[:joint]=m.overloads.map{|o|o.method_type.to_s}}
end
if ARGV[15]
  actual=report.filter_map do |r|
    r[:line] if r[:decoded] && !r[:decoded].include?("untyped") && r[:type]!="untyped"
  end
  raise unless actual==live
  report.each do |r|
    next unless examples[0]["trace"].include?(r[:line]) && !live.include?(r[:line])
    raise r.inspect unless r.fetch(:decoded).include?("untyped")
  end
  File.write("#{out}/live.json",JSON.generate(live))
end
File.write("#{out}/decoded.json",JSON.pretty_generate(report))
puts "checked #{groups.size} methods, #{pairs.size} paired"
read.each do |path,src|
  dest="#{out}/staged/#{path}"
  FileUtils.mkdir_p(File.dirname(dest))
  File.write(dest,src)
  raise unless File.read(dest)==src
end
loader=RBS::EnvironmentLoader.new
loader.add(path:Pathname("#{out}/staged"))
env=RBS::Environment.from_loader(loader).resolve_type_names
raise unless env.type_alias_decls.keys.any?{|k|k.to_s=="::oauth_request_value"}
def normalized(keys,idx,variants={})
  keys.map do |key|
    list=idx.fetch(key)
    raise unless list.one?
    path,m=list.first
    {key:JSON.generate([path,*key]),visibility:m.visibility.to_s,
     branches:variants.fetch(key){m.overloads.map{|v|v.method_type.to_s}}}
  end
end
def verify(path,expected,got)
  File.write(path,JSON.generate([expected,got]))
  log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Whole.lean"),path)
  raise log unless ok.success? && !log.include?("sorryAx")
  JSON.parse(log.lines.last)
end
expected=normalized(groups.keys,after,expected_branches)
bytes=read.keys.to_h{|p|[p,File.read("#{out}/staged/#{p}")]}
if ARGV[13]
  doc=RBS::Parser.parse_signature(bytes.fetch(corrected)).last.fetch(0)
  vars=doc.members.grep(RBS::AST::Members::InstanceVariable).select{|m|m.name==:@deadline}
  raise unless vars.one? && vars.first.type==RBS::Parser.parse_type(ivar)
  raise if bytes.fetch(corrected).include?("::BigDecimal")
  raise unless cut || env.class_decls.keys.any?{|k|k.to_s=="::ActiveSupport::Duration"}
end
observed=normalized(groups.keys,index(bytes,groups))
raise unless verify("#{out}/certificate.json",expected,observed)
i=groups.keys.index(["::Oauth::TokensController","false","token_response"])
[observed.take(612),observed.dup.tap{|a|a[i]=a[i].merge(visibility:"")},
 observed.dup.tap{|a|a[i]=a[i].merge(branches:a[i][:branches].reverse)},
 observed.dup.tap{|a|a[i]=a[i].merge(branches:after.fetch(groups.keys[i]).first.last.overloads.map{|v|v.method_type.to_s})}
].each_with_index do |bad,j|
  raise if verify("#{out}/mutation#{j}.json",expected,bad)
end
File.rename("#{out}/staged","#{out}/sig")
