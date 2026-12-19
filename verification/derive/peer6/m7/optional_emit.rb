require_relative "forward_catalog"
app,rails,src,base,core,out=ARGV
pin("#{app}/app/helpers/forms_helper.rb","f16c1688c2f9903bc5c7b08b823faccc13b701b0b381e59d3bd55193e6e8be67")
pin("#{rails}/actiontext/app/helpers/action_text/tag_helper.rb","e6715b1f0d75c6cedbacc9fbe58136f668763905013e7aae8998d41def375aa1")
pin("#{src}/actiontext/lib/action_text/editor.rb","0385967db87945e38983cdb9dbb26dde50fbb21b21ee74f9bb1361417c12b853")
pin("#{src}/actiontext/lib/action_text/editor/trix_editor.rb","e477862aad1284706a9beb18fe02810fc0358e7c85c1ecf05cee9d0da019a74e")
pin("#{src}/actionview/lib/action_view/helpers/form_helper.rb","8c4bb4a063c3bda744c04908dc9ee29415ae5a3ba2d9c0f9b6e769f542e09c04")
pin("#{src}/actionview/lib/action_view/helpers/capture_helper.rb","637da821b24ef00bd8f222238ddaf984d267c1a19443e5daa99dfe9473e26f6c")
expected,decoded=JSON.parse(pin("#{base}/certificate.json","19f5e94a7d809bc0b99fb9de42550747a151afd0b464583b1624b7647422925b"))
raise unless expected==decoded
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
lines=[]
names=%w[auto_submit_form_with rich_textarea_tag rich_text_area_tag]
Dir.glob("#{base}/sig/**/*.rbs").sort.flat_map do |path|
  RBS::Parser.parse_signature(File.read(path)).last.select{|d|d.respond_to?(:members)}.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).map{|m|[path,m]}
end.each do |path,m|
  name=m.name.to_s
  next unless names.include?(name)
  file=path.sub(base+"/",out+"/")
  auto=name==names.first
  args=auto ? ["::ActionView::Helpers::FormBuilder"] : []
  route=auto ? {autoForm:{standard:true}} : {editor:{trix:true}}
  before=m.location.source
  lhs,rhs=before.split(" ?{ (?) -> untyped } -> ")
  raise before unless rhs=="::String"
  after=before.sub("(?)","("+args.join(", ")+")")
  text=File.read(file)
  raise unless text.scan(before).one? && text.sub!(before,after)
  File.write(file,text)
  hits=RBS::Parser.parse_signature(File.read(file)).last.flat_map(&:members).select{|x|x.location.source==after}
  raise unless hits.one?
  lines<<{name:name,file:file.delete_prefix(out+"/"),route:route,lhs:lhs,rhs:rhs,before:before,after:hits.first.location.source,args:args}
  expected.each_with_index do |e,i|
    key=JSON.parse(e["key"])
    next unless key.first==file.delete_prefix(out+"/sig/") && key.last==name
    raise unless e["branches"].first.sub!("(?)","("+args.join(", ")+")")
    decoded[i]["branches"]=branches(hits.first)
  end
end
raise unless lines.map{|r|r[:name]}.tally==names.zip([15,16,16]).to_h && expected==decoded
raise unless expected.count{|e|names.include?(JSON.parse(e["key"]).last) && e["branches"].none?{|s|s.include?("(?)")}}==3
path="#{out}/lines.json"
bad=lines.map{|l|l.merge(route:l[:route].transform_values{|v|v.transform_values{false}})}
File.write(path,JSON.generate(lines+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/OptionalEmit.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*47+[false]*47
File.write("#{out}/certificate.json",JSON.generate([expected,decoded]))
p expected.count{|e|e["branches"].any?{|s|s.include?("?{ (?) -> untyped }")}}
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
