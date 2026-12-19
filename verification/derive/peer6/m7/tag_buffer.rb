require_relative "forward_catalog"
app,rails,base,out = ARGV
a,b = JSON.parse(pin("#{base}/certificate.json","b505a269d40027f03751cbcb2cfbea30d22e1d9ae6a1e1ca871e975d9b175ebf"))
raise unless a == b
def nodes(src)
  ast = Prism.parse(src)
  raise unless ast.success?
  all = [ast.value]
  all.each { |n| all.concat(n.compact_child_nodes) }
end
owners = {"app/helpers/invitations_helper.rb"=>"::InvitationsHelper",
          "app/helpers/leaves_helper.rb"=>"::LeavesHelper",
          "lib/rails_ext/action_text_tag_helper.rb"=>"::ActionText::TagHelper"}
tags = {}
File.readlines("#{__dir__}/view_yield.rb").drop_while { |x| x.chomp!="__END__" }.drop(1).each do |line|
  hash,path = line.split
  next unless owners.key?(path)
  nodes(pin("#{app}/#{path}",hash)).grep(Prism::DefNode).each do |n|
    next unless Prism::StatementsNode === n.body
    tail = n.body.body.last
    next unless Prism::CallNode === tail && tail.receiver&.slice == "tag"
    raise n.slice if nodes(n.slice).any? { |x| Prism::ReturnNode === x || Prism::BreakNode === x } || tail.safe_navigation?
    tags[n.name.to_s] = [owners.fetch(path),tail.name.to_s,path,n.location.start_line]
  end
end
raise tags.inspect unless tags.size == 8
src = pin("#{rails}/actionview/lib/action_view/helpers/tag_helper.rb","55d2a4656104480b80e07ba0d65f74406f43d17502789ad426d434f1f0031efb")
defs = nodes(src).grep(Prism::DefNode).to_h { |n| [n.name,n] }
raise unless defs.fetch(:content_tag_string).body.body.last.slice.end_with?(".freeze.html_safe") &&
  defs.fetch(:tag_string).body.body.last.name == :content_tag_string &&
  defs.fetch(:method_missing).body.body.last.name == :tag_string &&
  defs.fetch(:define_element).slice.include?("tag_string(")
raw,status = Open3.capture2("tar","xOzf","#{rails}/rails.tar.gz","rails-439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7/activesupport/lib/active_support/core_ext/string/output_safety.rb")
raise unless status.success? && Digest::SHA256.hexdigest(raw) == "599f1a179c3dd2bd6b60fd7b0c598b1f61d842c3a5e9e0713dc63636d4632a27"
raise unless nodes(raw).grep(Prism::DefNode).find { |x| x.name == :html_safe }.body.slice == "ActiveSupport::SafeBuffer.new(self)"
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
def refine_return(t)
  raise t unless t.end_with?(" -> ::String")
  t.delete_suffix("::String")+"::ActiveSupport::SafeBuffer"
end
links = []
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  src = File.read(path)
  changes = []
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      name = m.name.to_s
      next unless tags.key?(name)
      owner,tag = tags.fetch(name)
      next unless decl.name.to_s == owner || decl.name.to_s.end_with?("::_View")
      raise unless m.overloads.one? && m.kind == :instance
      t = m.overloads.first.method_type
      links << {host:decl.name.to_s,owner:,name:,tag:,prior:t.to_s}
      changes << [t.location.start_pos,t.location.end_pos,refine_return(t.location.source)]
    end
  end
  changes.reverse_each { |i,j,s| src[i...j] = s }
  File.write(path,src) unless changes.empty?
end
raise links.size.inspect unless links.size == 124
builder,classes = builder(out)
interfaces = builder.env.interface_decls.keys.to_h { |k| [k.to_s,k] }
links.each do |link|
  host = link.fetch(:host)
  defn = interfaces[host] ? builder.build_interface(interfaces[host]) : builder.build_instance(classes.fetch(host))
  m = defn.methods.fetch(link[:name].to_sym)
  raise unless m.defined_in.to_s == host && m.accessibility == :public && m.method_types.one?
  link[:decoded] = m.method_types.first.to_s
  raise unless link[:decoded] == refine_return(link[:prior])
end
proposal = a.map do |e|
  _,owner,side,name = JSON.parse(e.fetch("key"))
  next e unless tags[name]&.first == owner && side == "false"
  e.merge("branches"=>e.fetch("branches").map { |t| refine_return(t) })
end
read = b.map do |e|
  _,owner,side,name = JSON.parse(e.fetch("key"))
  row = links.find { |l| l[:host] == owner && l[:name] == name && side == "false" }
  row ? e.merge("branches"=>[row[:decoded]]) : e
end
raise unless read == proposal && (proposal-a).size == 8
File.write("#{out}/certificate.json",JSON.generate([proposal,read]))
File.write("#{out}/links.json",JSON.generate(links))
File.write("#{out}/sources.json",JSON.generate(tags))
p tags.keys
