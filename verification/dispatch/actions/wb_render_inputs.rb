require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
# Frozen, manually reviewed render routes. A token match alone never grants a route.
def sites(root,paths,name)
  paths.flat_map do |path|
    File.readlines(File.join(root,path)).each_with_index.filter_map do |line,i|
      [path,i+1,line] if line.match?(/\b#{name}\b/)
    end
  end
end
button=sites(root,paths,"translation_button").reject{|_,_,l| l.include?("def translation_button")}
raise unless button.size==26 && button.all?{|p,_,l| p.end_with?(".erb") && l.match?(/<%= translation_button\(:[a-z_]+\) %>/)}
forward=sites(root,paths,"translations_for")
raise unless forward.size==2 && forward.last.last.strip=="translations_for(translation_key)"
routes=[
 ["literal","translations_helper","translation_button",button,{"untyped translation_key"=>"::Symbol translation_key"},["view self includes helper","only literal symbol entries"]],
 ["forward","translations_helper","translations_for",[forward.last],{"untyped translation_key"=>"::Symbol translation_key"},["literal","tag capture preserves self and lexical argument"]],
 ["show","arrangement_helper","arrangement_tag",[["app/views/books/show.html.erb",76]],{"untyped book"=>"::Book book"},["BooksController show callback set_book returns assigned Book","no alternative render entry or intervening write"]],
 ["stream","turbo_stream_actions_helper","scroll_into_view",[["app/views/leafables/create.turbo_stream.erb",7]],
   {"untyped id"=>"::Leaf id","animation: untyped"=>"animation: ::Symbol?","} -> untyped"=>"} -> ::String"},
   ["LeafablesController create turbo render after Book#press returns Leaf","position preserves ivar","turbo_stream dispatches to TagBuilder with helper prepended","animation symbol or default nil","turbo_stream_action_tag returns SafeBuffer <: String"]]
]
raise unless File.read(base+"/book.rbs").match?(/def press: .* -> ::Leaf$/)
raise unless File.read(base+"/books_controller.rbs").match?(/def set_book: .* -> ::Book$/)
# Check lookup before emitting any proposals.
facts=JSON.parse(File.read(full+"/facts.json"))
outside=facts.fetch("outside").map{|x| x.fetch("namespace")}
builder=outside.fetch(outside.index{|x| x["name"]=="Turbo::Streams::TagBuilder"})
helper=outside.find{|x| x["name"]=="Turbo::Streams::ActionHelper"}
raise unless builder["prepends"]==["TurboStreamActionsHelper"] && builder["includes"]==[helper.fetch("name")]
tag="turbo_stream_action_tag"
app=facts["namespaces"].find{|x| x["name"]=="TurboStreamActionsHelper"}
raise if [app,builder].any?{|x| x["defined_methods"].any?{|m| m["name"]==tag}}
contract=helper["defined_methods"].find{|m| m["name"]==tag && !m["singleton"]}
raise unless contract["visibility"]=="public" && contract["parameters"]==[
  %w[req action],%w[key target],%w[key targets],%w[key template],%w[keyrest attributes]]
stream=routes.last
result=stream[4].delete("} -> untyped")
api=stream.last.pop
routes << ["tag",stream[1],stream[2],stream[3],{"} -> untyped"=>result},
           ["stream",builder["prepends"],builder["name"],helper["name"],contract,api]]
raise unless File.read(base+"/set_book_leaf.rbs").match?(/def set_leaf: .* -> ::Leaf$/)
# Audit the incoming template edges separately from the partial's outgoing calls.
parents=paths.grep(/\.erb$/).flat_map do |p|
  File.readlines(root+"/"+p).each_with_index.filter_map do |l,i|
    [p,i+1] if l.match?(%r{render "(books/create_buttons|leaves/header|leafables/edit_header|leaves/edit_footer|leaves/navigation)"})
  end
end
raise unless parents.size==9
add=lambda do |key,file,name,count,changes,requires|
  calls=sites(root,paths,name).select{|p,_,_| p.end_with?(".erb")}
  raise unless calls.size==count
  routes << [key,file,name,calls,changes,requires+[parents]]
end
add.call("parts","books_helper","book_part_create_button",3,
  {"untyped book"=>"::Book book","untyped kind"=>"(singleton(::Page) | singleton(::Picture) | singleton(::Section)) kind"},
  ["show","book local from show","stable lexical class constants"])
leaf=["LeafablesController subclasses inherit SetBookLeaf callback","normal show/edit set_leaf before render","no ivar collision or reassignment"]
add.call("previous","books_helper","link_to_previous_leafable",2,{"untyped leaf"=>"::Leaf leaf"},leaf)
add.call("next","books_helper","link_to_next_leafable",2,{"untyped leaf"=>"::Leaf leaf"},leaf)
add.call("toggle","books/editing_helper","editing_mode_toggle_switch",4,
  {"untyped leaf"=>"::Leaf leaf","checked: untyped"=>"checked: bool","} -> untyped"=>"} -> ::String"},
  leaf+["literal checked","successful HTML partial render returns String"])
toggle=routes.pop
routes << [*toggle.first(4),toggle[4].slice("untyped leaf"),leaf+["toggle","leaf"]]
routes << ["checked",*toggle[1,3],toggle[4].slice("checked: untyped"),["toggle","checked literals"]]
routes << ["html",*toggle[1,3],toggle[4].slice("} -> untyped"),["toggle","successful HTML partial render returns String"]]
add.call("nav","leaves_helper","leaf_nav_tag",1,{"untyped leaf"=>"::Leaf leaf"},leaf+["leaf"])
%w[active with_leafables positioned].each do |scope|
  raise unless File.read(base+"/leaf.rbs").lines.any?{|l| l.start_with?("  def #{scope}:") && l.end_with?(" -> ::Leaf::ActiveRecord_Relation\n")}
end
add.call("listing","books_helper","link_to_first_leafable",1,
  {"untyped leaves"=>"::Leaf::ActiveRecord_Relation leaves"},["show","association scopes preserve relation","no later write to collection ivar"])
# Compare saved compiled template calls against reviewed source sites, including duplicates.
lookup={}
facts.fetch("templates").each do |t|
  code=t["code"]
  next unless code
  tree=Prism.parse(code)
  todo=[tree.value]
  until todo.empty?
    node=todo.pop
    todo.concat(node.compact_child_nodes)
    next unless node.is_a?(Prism::CallNode) && %i[editing_mode_toggle_switch leaf_nav_tag link_to_first_leafable].include?(node.name)
    raise unless tree.success? && !node.receiver && !t["owners"].empty?
    args=node.arguments.arguments
    name=node.name.to_s
    owner=name=="leaf_nav_tag" ? "LeavesHelper" : name=="editing_mode_toggle_switch" ? "Books::EditingHelper" : "BooksHelper"
    t["owners"].each do |controller|
      raise unless facts["views"].any?{|v| v["owner"]==controller && v["helpers"].include?(owner)}
    end
    expected={"leaf_nav_tag"=>"leaf","editing_mode_toggle_switch"=>"@leaf","link_to_first_leafable"=>"@leaves"}
    raise unless args.first.slice==expected.fetch(name)
    if name=="editing_mode_toggle_switch"
      raise unless args.size==2 && args.last.slice.match?(/\Achecked: (true|false)\z/)
    else
      raise unless args.one?
    end
    (lookup[name]||=[]) << t.slice("path","owners","rendered_by","default_render").merge(offset:node.location.start_offset)
  end
end
routes.last(5).each do |_,_,name,entries,_,requires|
  evidence=lookup.fetch(name)
  raise unless evidence.map{|e| e["path"]}.sort==entries.map(&:first).sort
  requires << evidence
end
FileUtils.cp_r(base,out)
ledger=routes.map do |key,file,name,entries,changes,requires|
  path=out+"/"+file+".rbs"
  before=File.read(path)
  old=before.lines.select{|l| l.start_with?("  def #{name}:")}
  raise unless old.one?
  line=old.first.dup
  changes.each{|a,b| raise unless line.sub!(a,b)}
  blocked=!(hold & ([key]+requires)).empty? || (hold.include?("leaf") && %w[previous next].include?(key)) || (key=="forward" && hold.include?("literal"))
  after=blocked ? before : before.sub(old.first){line}
  RBS::Parser.parse_signature(after)
  File.write(path,after)
  {key:,owner:before.lines.grep(/^module /).first.split[1],name:,entries:entries.map{|p,i,_|[p,i]},
   requires:,blocked:,before:old.first,proposal:line}
end
File.write(out+".json",JSON.pretty_generate({boot:,source:"45422f2d243e364d9ec69baae28eafca5f330164",
  requires:["closed reviewed template callers","stable helper owners, callbacks, APIs, no reflective entries"],
  invalidate:"recheck on tree, boot, lookup, upstream RBS or contract change; HOLD route and dependents",
  verified:false,rename:false,ledger:}))
