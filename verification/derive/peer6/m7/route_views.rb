require_relative "forward_catalog"
require "prism"
app,facts,base,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
pin("#{app}/config/routes.rb","c77d3a05fcb43218e8f0aaef3205d1f5c7cf6bbbe0bb3f52f411430515c0b15e")
raise unless f["route_helpers"].include?("book_leaves_moves_url") &&
  f["routes"].one?{|r|r.values_at("path","line","controller","action")==["config/routes.rb",47,"::Books::Leaves::MovesController","create"]}
["books","arrangement"].zip(%w[32e1f733cf0590c4cfa54ceafd7b797e859924c51396b1949bae5c11713b150f 4671dac419ac748c5397855bfe9799688f9d2f05b6215abea3124bef196a8675],%i[book_toc_tag arrangement_tag]).each do |helper,digest,name|
  src=pin("#{app}/app/helpers/#{helper}_helper.rb",digest)
  body=Prism.parse(src).value.statements.body.first.body.body.grep(Prism::DefNode).find{|x|x.name==name}
  calls=[]
  body.breadth_first_search{|x|calls<<x if Prism::CallNode===x && x.name==:book_leaves_moves_url;false}
  raise unless calls.one? && calls.first.slice=="book_leaves_moves_url(book)" && body.parameters.requireds.first.name==:book
end
a,b=JSON.parse(pin("#{base}/certificate.json","fad055185d94de0249c3fe18a221c7544e4aea6b71418c5dd0489bce6b12f13a"))
raise unless a==b
def authored(a,owner,name)
  hits=a.select{|x|JSON.parse(x["key"]).drop(1)==[owner,"false",name]}
  raise unless hits.one? && hits.first["branches"].one?
  hits.first
end
peer=authored(a,"::ArrangementHelper","arrangement_tag")
candidate=RBS::Parser.parse_method_type(peer["branches"].first).type.required_positionals.first.type.to_s
raise unless candidate=="::Book"
primary=authored(a,"::BooksHelper","book_toc_tag")
before=primary["branches"].first
extra=before.sub("untyped book","#{candidate} book")
raise unless before!=extra
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
primary["branches"].unshift(extra)
domain=[]
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  s=File.read(path)
  edits=[]
  RBS::Parser.parse_signature(s).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      next unless m.name==:book_toc_tag
      owner=decl.name.to_s
      raise unless (owner=="::BooksHelper" || owner.end_with?("::_View")) && branches(m)==[before] && m.kind==:instance
      loc=m.overloads.first.method_type.location
      edits<<[loc.start_pos,loc.end_pos]
      domain<<[path.delete_prefix(out+"/sig/"),owner]
    end
  end
  edits.sort.reverse_each{|i,j|s[i...j]=extra+"\n    | "+before}
  File.write(path,s) unless edits.empty?
end
raise unless domain.uniq.size==15 && domain.size==15
File.write("#{out}/domain.json",JSON.generate(domain))
files={}
b.each do |e|
  path,owner,side,name=JSON.parse(e.fetch("key"))
  ds=files[path] ||= RBS::Parser.parse_signature(File.read("#{out}/sig/#{path}")).last
  ms=ds.select{|decl|[owner,owner+"::_Record"].include?(decl.name.to_s)}.flat_map(&:members)
    .grep(RBS::AST::Members::MethodDefinition).select{|m|m.name.to_s==name && m.kind==(side=="true" ? :singleton : :instance)}
  raise name unless ms.one?
  e["branches"]=branches(ms.first)
  e["visibility"]=ms.first.visibility.to_s
end
raise a.zip(b).find{|x,y|x!=y}.inspect unless a==b
File.write("#{out}/certificate.json",JSON.generate([a,b]))
