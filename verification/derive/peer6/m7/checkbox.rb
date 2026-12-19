require_relative "forward_catalog"
facts,src,base,out=ARGV
models=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))["models"]
DATA.each_line{|line|sha,path=line.split;pin("#{src}/#{path}",sha)}
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
FileUtils.cp("#{base}/certificate.json",out)
targets=models.flat_map do |m|
  m["attributes"].filter_map do |a|
    next unless a["type"]=="ActiveModel::Type::Boolean" && a["writes"]=="bool"
    file="#{out}/sig/#{m["name"].downcase}.rbs"
    name=a["name"]+"="
    ty=a["null"] ? "bool?" : "bool"
    text=File.read(file)
    line="  def #{name}: (#{ty}) -> #{ty}"
    extra=%w[0 1].map{|v|"    | (\"#{v}\") -> \"#{v}\""}.join("\n")
    raise unless text.scan(line).one? && text.sub!(line,line+"\n"+extra)
    File.write(file,text)
    ["::"+m["name"],name,ty]
  end
end
b,map=builder(out)
rows=targets.flat_map do |owner,name,ty|
  m=b.build_instance(map.fetch(owner)).methods.fetch(name.to_sym)
  raise unless m.accessibility==:public && [owner,owner+"::_Record"].include?(m.defined_in.to_s)
  first,*rest=m.method_types
  raise unless first.to_s=="(#{ty}) -> #{ty}"
  rest.map do |mt|
    input=mt.type.required_positionals.fetch(0).type
    output=mt.type.return_type
    raise unless RBS::Types::Literal===input && RBS::Types::Literal===output
    {owner:owner,name:name,input:input.literal,output:output.literal}
  end
end
raise unless rows.size==6 && rows.each_slice(2).all?{|pair|pair.map{|e|e[:input]}==%w[0 1]}
bad=rows.flat_map{|r|[r.merge(output:"bool"),r.merge(input:"",output:"")]}
file="#{out}/branches.json"
File.write(file,JSON.generate(rows+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/Checkbox.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*6+[false]*12
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
__END__
db7cc06c3264fdc1e0eb4c48c4ac6341983c7404df63c3f9628febd4420da73c activerecord/lib/active_record/attribute_methods/write.rb
3e1f87ebafbd02cfab980943f997f359c9652ef681d7849f1d92587fdad4dedc activemodel/lib/active_model/attribute_set.rb
a90cc889ccd5c33b83da81741498cb0eee5bd269df7b65b874aa1e9a9a846af4 activemodel/lib/active_model/type/boolean.rb
8c4bb4a063c3bda744c04908dc9ee29415ae5a3ba2d9c0f9b6e769f542e09c04 actionview/lib/action_view/helpers/form_helper.rb
