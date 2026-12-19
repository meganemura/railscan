require_relative "forward_catalog"
app,rails,base,out=ARGV
DATA.each_line do |line|
  h,p=line.split
  pin("#{p.start_with?("actionview/") ? rails : app}/#{p}",h)
end
names=%i[house_toolbar house_toolbar_button house_toolbar_file_upload_button
  arrangement_tag book_part_create_button book_toc_tag button_to_copy_to_clipboard
  web_share_button leaf_item_tag leaf_nav_tag leafable_edit_form]
def walk(x)
  nodes=[x]
  nodes.each{|n|nodes.concat(n.compact_child_nodes)}
end
paths={}
Dir.glob("#{app}/{app/helpers,lib/rails_ext}/**/*.rb").sort.each do |file|
  tree=Prism.parse_file(file)
  raise file unless tree.success?
  walk(tree.value).grep(Prism::DefNode).each do |fn|
    next unless names.include?(fn.name)
    raise if paths.key?(fn.name) || !fn.parameters.block
    nodes=walk(fn.body)
    raise unless nodes.grep(Prism::YieldNode).empty?
    edges=nodes.grep(Prism::CallNode).select{|n|Prism::BlockArgumentNode===n.block}
    raise fn.slice unless edges.one? && ["&","&block"].include?(edges.first.block.slice)
    edge=edges.first
    site=case edge.receiver&.slice
    when "tag"
      raise unless %i[div ol button li nav house_md_toolbar].include?(edge.name)
      "tag"
    when nil
      case edge.name
      when :button_to then "button"
      when :capture
        raise unless fn.body.body.last.slice.start_with?("tag.label") && !edge.arguments
        "labelCapture"
      when :form_with then "form"
      end
    end
    raise fn.slice unless site
    paths[fn.name]={site:site,defaultBuilder:site=="form"}
  end
end
raise unless paths.size==11
args={"tag"=>["::ActionView::Helpers::TagHelper::TagBuilder"],"button"=>[],
  "labelCapture"=>[],"form"=>["::ActionView::Helpers::FormBuilder"]}
def revise(line,vector)
  before,after=line.split(" ?{ (?) -> untyped } -> ",-1)
  raise line unless after
  [before+" ?{ ("+vector.join(", ")+") -> untyped } -> "+after,before,after]
end
expected,read=JSON.parse(pin("#{base}/certificate.json","350d3e7e6327a9a9421c21df30779a16d5c599338c299d148b89ec5640fdc06e"))
raise unless expected==read
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
proofs={}
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |f|
  text=File.read(f)
  next unless names.any?{|n|text.include?("def #{n}:")}
  changes=[]
  RBS::Parser.parse_signature(text).last.each do |owner|
    owner.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      next unless path=paths[m.name]
      raise unless m.kind==:instance && m.overloads.one?
      vector=args.fetch(path[:site])
      old=m.location.source
      fresh,left,right=revise(old,vector)
      key=[f.delete_prefix(out+"/sig/"),owner.name.to_s,"false",m.name.to_s]
      raise if proofs.key?(key)
      proofs[key]={path:path,arguments:vector,oldLine:old,newLine:fresh,lhs:left,rhs:right}
      changes<<[old,fresh]
    end
  end
  changes.each{|old,new_text|raise unless text.scan(old).one?;text.sub!(old,new_text)}
  File.write(f,text)
end
b,n=builder(out)
owners=0
proofs.each do |key,row|
  file,owner,_,name=key
  if owner.end_with?("::_View")
    defn=b.build_interface(b.env.interface_decls.keys.find{|k|k.to_s==owner})
  else
    defn=b.build_instance(n.fetch(owner))
    owners+=1
  end
  m=defn.methods.fetch(name.to_sym)
  raise owner unless m.defined_in.to_s==owner && m.method_types.one?
  mt=m.method_types.first
  block=mt.block
  raise unless !block.required && block.type.required_positionals.map{|p|p.type.to_s}==row[:arguments] &&
    block.type.rest_positionals.nil? && block.type.optional_positionals.empty?
  next if owner.end_with?("::_View")
  [expected,read].each_with_index do |ledger,i|
    rows=ledger.select{|e|JSON.parse(e["key"])==key}
    raise key.inspect unless rows.one? && rows.first["branches"].one?
    rows.first["branches"]=[i.zero? ? revise(rows.first["branches"].first,row[:arguments]).first : mt.to_s]
  end
end
raise unless owners==11 && expected==read
cases=proofs.values
bad=cases.map{|x|x.merge(arguments:["Other"])}+
  cases.select{|x|x[:path][:site]=="form"}.map{|x|x.merge(path:x[:path].merge(defaultBuilder:false))}
File.write("#{out}/cases.json",JSON.generate(cases+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ViewYield.lean","#{out}/cases.json")
raise log.lines.first(3).join unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*cases.size+[false]*bad.size
p [owners,cases.size,bad.size,paths.values.map{|x|x[:site]}.tally]
File.write("#{out}/links.json",JSON.generate(proofs.to_a))
File.write("#{out}/certificate.json",JSON.generate([expected,read]))
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
__END__
cd97cd7518f51bb476dc2d6412b7a66139eddf0a972618885f4c5416b133b87d  app/helpers/invitations_helper.rb
32e1f733cf0590c4cfa54ceafd7b797e859924c51396b1949bae5c11713b150f  app/helpers/books_helper.rb
404200141c9b03a3eba821238d781894dc1aa0f810618d979cced0ea006468ec  app/helpers/leaves_helper.rb
4671dac419ac748c5397855bfe9799688f9d2f05b6215abea3124bef196a8675  app/helpers/arrangement_helper.rb
9b839bbd4f288e7beb9232d1239cf555600a70b46f6238a6555df6f4b1d53f7b  lib/rails_ext/action_text_tag_helper.rb
839a4a9d7c76671c016019d34c22187c15cc78728bf4b651a896750985e9ce89  actionview/lib/action_view/helpers/navigation_helper.rb
55d2a4656104480b80e07ba0d65f74406f43d17502789ad426d434f1f0031efb  actionview/lib/action_view/helpers/tag_helper.rb
8c4bb4a063c3bda744c04908dc9ee29415ae5a3ba2d9c0f9b6e769f542e09c04  actionview/lib/action_view/helpers/form_helper.rb
637da821b24ef00bd8f222238ddaf984d267c1a19443e5daa99dfe9473e26f6c  actionview/lib/action_view/helpers/capture_helper.rb
17fcbb89087021bbac7bbdef83fba2f769220ebd7554ac870098f32c849fcef0  actionview/lib/action_view/helpers/output_safety_helper.rb
