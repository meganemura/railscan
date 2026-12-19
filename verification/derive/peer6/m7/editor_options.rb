require_relative "forward_catalog"
rails,base,out=ARGV
source=pin("#{rails}/actiontext/app/helpers/action_text/tag_helper.rb","e6715b1f0d75c6cedbacc9fbe58136f668763905013e7aae8998d41def375aa1")
raise unless source.include?("alias_method :rich_text_area_tag, :rich_textarea_tag")
expected,decoded=JSON.parse(pin("#{base}/certificate.json","350d3e7e6327a9a9421c21df30779a16d5c599338c299d148b89ec5640fdc06e"))
raise unless expected==decoded
names=%i[rich_text_area_tag rich_textarea_tag]
old="(untyped name, ?untyped value, ?untyped options) ?{ (?) -> untyped } -> ::String"
profile="(::String name, ?::String? value, ?{ ?name: ::String, ?value: ::String, ?class: ::String, ?data: ::Hash[::Symbol, ::String] } options) ?{ (?) -> untyped } -> ::String"
raise unless RBS::Parser.parse_method_type(profile).to_s==profile
abort unless system("lean","#{__dir__}/EditorOptions.lean")
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
def scan(dir,names)
  rows={}
  Dir.glob("#{dir}/sig/**/*.rbs").sort.each do |path|
    text=File.read(path)
    next unless text.include?("rich_textarea_tag") || text.include?("rich_text_area_tag")
    RBS::Parser.parse_signature(text).last.each do |d|
      d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        next unless names.include?(m.name)
        key=[path.delete_prefix(dir+"/sig/"),d.name.to_s,"false",m.name.to_s]
        raise if rows.key?(key) || m.kind!=:instance
        rows[key]=branches(m)
      end
    end
  end
  rows
end
prior=scan(base,names)
raise unless prior.size==32 && prior.values.uniq==[[old]] &&
  prior.keys.group_by{|k|k.take(2)}.values.all?{|ks|ks.size==2}
prior.each_key do |path,owner,_,name|
  f="#{out}/sig/#{path}"
  text=File.read(f)
  row="  def #{name}: #{old}"
  raise unless text.lines.map(&:chomp).count(row)==1
  File.write(f,text.sub(row,"  def #{name}: #{profile}"))
end
actual=scan(out,names)
raise unless actual==prior.transform_values{[profile]}
b,n=builder(out)
hits=0
actual.each_key do |key|
  _,owner,_,name=key
  if owner=="::ActionText::TagHelper"
    hits+=1
    [expected,decoded].each_with_index do |ledger,i|
      rows=ledger.select{|e|JSON.parse(e.fetch("key"))==key}
      raise unless rows.one? && rows.first["branches"]==[old]
      rows.first["branches"]=i.zero? ? [profile] : actual.fetch(key)
    end
    definition=b.build_instance(n.fetch(owner))
  else
    raise owner unless owner.end_with?("::_View")
    type=b.env.interface_decls.keys.find{|k|k.to_s==owner}
    definition=b.build_interface(type)
  end
  m=definition.methods.fetch(name.to_sym)
  raise owner unless m.defined_in.to_s==owner && m.method_types.map(&:to_s)==[profile]
end
raise unless hits==2 && expected==decoded
File.write("#{out}/certificate.json",JSON.generate([expected,decoded]))
File.write("#{out}/dependencies.json",JSON.generate({keys:actual.keys,coverage:false,requires:[
  "ordinary symbol keys, no unmodeled overrides, mutable data, string URL values",
  "optional converted text, renderer yields String, stable editor and dispatch"
]}))
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
