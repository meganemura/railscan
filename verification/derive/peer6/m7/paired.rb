require_relative "correspond"
require "open3"
root,ir,table,out=ARGV
def pin(path,digest)
  bytes=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(bytes)==digest
  bytes
end
base=pin(table,"7070d2a5fac8204632a51e1c5c055d6f15be8862b4a1beda87bcc8bec685667e").lines
rows=JSON.parse(pin(ir,"5b6d348f333c005037c413daa13caffbe20cc5e2cee245af52fca897a357371a"))
files=DATA.readlines.to_h{|l|sha,path=l.split;[path,sha]}
files.each{|path,sha|pin(File.join(root,path),sha)}
schema=File.read("#{root}/db/schema.rb")
raise unless schema.include?('create_table "users",') && schema.include?('create_table "accesses",') &&
  schema.split('create_table "accesses",').last.split("  end").first.include?('t.integer "user_id", null: false')
names=%w[update_with_access update_access update_accesses given_ids uploaded_files_only]
hits=[]
definition=nil
Dir.glob("#{root}/app/**/*.rb").sort.each do |path|
  rel=path.delete_prefix("#{root}/")
  ast=Prism.parse(File.binread(path))
  raise unless ast.success?
  stack=[ast.value]
  until stack.empty?
    n=stack.pop
    if Prism::CallNode===n && names.include?(n.name.to_s)
      raise rel unless files.key?(rel)
      hits<<[n.name.to_s,rel,n.location.start_line,n.slice]
    elsif Prism::DefNode===n && n.name==:update_with_access && rel=="app/models/book/accessable.rb"
      definition=n
    end
    stack.concat(n.compact_child_nodes)
  end
end
raise hits.inspect unless hits.group_by(&:first).transform_values{|xs|xs.map{|x|x[2]}.sort}==
  names.zip([[60],[12,51,77,106],[27,55],[60,60],[8,99]]).to_h
target=rows.select{|r|r["owner"]=="Book::Accessable" && r["name"]=="update_with_access"}
raise unless target.one? && target.first["sha"]==files.fetch(target.first["file"])
class PairedReplay < Replay
  def match(n,e)
    if Prism::TrueNode===n || Prism::FalseNode===n
      raise unless e.fetch("node").fetch_values("op","arg","xs")==[n.slice,"",[]]
    else
      super
    end
  end
end
audit=PairedReplay.new(target.first["sha"])
audit.match(definition.body,target.first["ir"])
Dir.mkdir(out)
File.write("#{out}/body.json",JSON.generate(target.first["ir"]))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"Paired.lean"),"#{out}/body.json")
raise log unless status.success?
puts log
ed="::Array[::Integer?]"
ids="::Array[::Integer]"
params="::ActionController::Parameters"
access="module ::Book::Accessable"
books="class ::BooksController"
rules=[
  ["module ::UploadedFiles","uploaded_files_only",true,"(#{params}, *::Symbol) -> #{params}",{905=>"::Symbol",906=>params,907=>params},[:permit]],
  [books,"book_params",true,"() -> #{params}",{197=>params},[907]],
  ["class ::PicturesController","leafable_params",true,"() -> #{params}",{812=>params},[907]],
  [books,"given_ids",true,"(::Symbol) -> #{ids}?",{203=>"::Symbol",204=>"#{ids}?"},[:ids]],
  [access,"update_with_access",false,"(#{params}, ?editors: #{ids}?, ?readers: #{ids}?) -> bool",
    {171=>params,172=>"#{ids}?",173=>"#{ids}?"},[197,204,174]],
  [access,"update_access",false,"(editors: #{ed}, readers: #{ids}) -> ::Integer",
    {168=>ed,169=>ids,170=>"::Integer"},[172,173,:paired,:other,:delete]],
  [access,"resync_access",true,"() -> ::Integer",{165=>"::Integer"},[170]],
  [books,"update_accesses",true,"(::Book) -> ::Integer",{214=>"::Book",215=>"::Integer"},[170,:book]]
]
raise unless base[173].end_with?("\treturn\tbool\n")
premises={permit:"normal permit and Parameters#reject preserve Parameters; symbol names",
  ids:"persisted Current.user with integer id, normal map(&:to_i) integer, parameter key Symbol",
  paired:"ordinary nil? and !=, complete guard path, no mutation of ID array contents during update",
  other:"DemoContent user with nullable id; pluck nonnull integer; controller calls with integer arrays",
  delete:"standard where.not.delete_all normal Integer and no nonlocal exit from collect",
  book:"saved or loaded Book"}
File.write("#{out}/ledger.json",JSON.pretty_generate({files:files,schema:Digest::SHA256.hexdigest(schema),
  edges:hits,guard_sites:audit.keys,premises:premises,common:"closed direct callers, stable dispatch and bindings, standard owner lookup",rules:rules}))
[:all,:paired,:other,:ids,:permit].each do |cut|
  rows=base.dup
  active=[]
  rules.each do |owner,name,priv,signature,adds,deps|
    next unless deps.all?{|dep|Integer===dep ? !rows[dep-1].end_with?("\tuntyped\n") : dep!=cut}
    adds.each do |i,ty|
      fields=rows.fetch(i-1).chomp.split("\t")
      raise [i,fields].inspect unless fields.take(3)==[owner.split.last,"false",name] && fields.last=="untyped"
      rows[i-1]=rows[i-1].sub(/untyped$/,ty)
    end
    active<<[owner,name,priv,signature]
  end
  file=active.map{|o,m,p,s|"#{o}\n  #{p ? 'private ' : ''}def #{m}: #{s}\nend\n"}.join
  path="#{out}/#{cut}"
  File.write("#{path}.rbs",file)
  ds=RBS::Parser.parse_signature(File.read("#{path}.rbs")).last
  raise unless ds.size==active.size
  ds.zip(active).each do |d,(o,m,p,s)|
    decl=d.members.first
    raise unless d.name.to_s==o.split.last && d.members.one? && decl.name.to_s==m && decl.kind==:instance &&
      (decl.visibility==:private)==p && decl.overloads.one? && decl.overloads.first.method_type==RBS::Parser.parse_method_type(s)
  end
  File.write("#{path}.tsv",rows.join)
  data=rows.drop(1).map{|l|l.chomp.split("\t")}
  p [cut,data.count{|r|r.last!="untyped"},data.group_by{|r|r.take(3)}.values.map{|g|g.map{|x|x.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
end
__END__
918b58c693d88d65a0d9672711d044760264668965ecd52c78ea0fb0baa21515  app/models/book/accessable.rb
e8b29470c36c472835b2805862e59aae6efb6c1ef04a7b8ac66d19a2c1c63756  app/models/demo_content.rb
cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba  app/controllers/books_controller.rb
2e589f689277e251406d2aa85d82da6923553a55134215e61d7fefadfdddee35  app/controllers/pictures_controller.rb
6cc3e8e5fb45ef90b4093a7c40d156e84353a6d529d6fba55918d1c0c38ff838  app/controllers/concerns/uploaded_files.rb
