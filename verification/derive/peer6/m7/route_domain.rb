require_relative "forward_catalog"
app,facts,base,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
pin("#{app}/config/routes.rb","c77d3a05fcb43218e8f0aaef3205d1f5c7cf6bbbe0bb3f52f411430515c0b15e")
raise unless f["route_helpers"].include?("book_leaves_moves_url") &&
  f["routes"].one?{|r|r["path"]=="config/routes.rb" && r["line"]==47 &&
    r["controller"]=="::Books::Leaves::MovesController" && r["action"]=="create"}
b,n=builder(base)
def method_for(b,n,owner,name)
  m=b.build_instance(n.fetch("::"+owner)).methods.fetch(name)
  raise unless m.method_types.one?
  m.method_types.first
end
src=pin("#{app}/app/helpers/books_helper.rb","32e1f733cf0590c4cfa54ceafd7b797e859924c51396b1949bae5c11713b150f")
pin("#{app}/app/helpers/arrangement_helper.rb","4671dac419ac748c5397855bfe9799688f9d2f05b6215abea3124bef196a8675")
fn=Prism.parse(src).value.statements.body.first.body.body.grep(Prism::DefNode).find{|x|x.name==:book_toc_tag}
nodes=[fn.body]
nodes.each{|x|nodes.concat(x.compact_child_nodes)}
raise unless nodes.grep(Prism::LocalVariableReadNode).map(&:name)==[:book] &&
  nodes.grep(Prism::CallNode).one?{|x|x.slice=="book_leaves_moves_url(book)"}
peer=method_for(b,n,"ArrangementHelper",:arrangement_tag)
arg=peer.type.required_positionals.first.type.to_s
m=method_for(b,n,"BooksHelper",:book_toc_tag)
raise unless arg=="::Book" && m.type.required_positionals.first.type.to_s=="untyped" &&
  m.type.return_type.to_s=="::ActiveSupport::SafeBuffer"
sig=m.to_s.sub("untyped book","#{arg} book")
raise unless RBS::Parser.parse_method_type(sig).type.required_positionals.first.type.to_s==arg
abort unless system("lean","#{__dir__}/RouteDomain.lean")
Dir.mkdir(out)
File.write("#{out}/proposal.json",JSON.generate({slot:220,admissible:sig,coverage:false,
  requires:["record URL normal result String","tag.ol normal result SafeBuffer after data and block effects"]}))
