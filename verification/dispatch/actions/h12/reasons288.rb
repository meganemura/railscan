load File.join(__dir__,"vote286.rb")
root=ARGV.fetch(0)
src,_,_,pins=Inputs238.read(root,"verify230")
held=ENV.fetch("HOLD","").split(",")
table={}
file="app/models/vote.rb"
cls=Prism.parse(src.fetch(file)).value.statements.body.grep(Prism::ClassNode).first
cls.body.body.grep(Prism::ConstantWriteNode).each do |assignment|
  expr=assignment.value
  next unless Prism::CallNode===expr && expr.name==:freeze && !expr.arguments && !expr.block
  hash=expr.receiver
  deps=%w[stable_constants core_hash literal_freeze]
  prior={}
  if Prism::CallNode===hash && hash.name==:merge && !hash.block && hash.arguments.arguments.one?
    source=table.fetch(hash.receiver.slice)
    deps+=source[:deps]+["core_merge"]
    prior=source[:entries]
    hash=hash.arguments.arguments.first
  end
  next unless Prism::HashNode===hash && !hash.elements.empty? && hash.elements.all?{|pair|Prism::AssocNode===pair && Prism::StringNode===pair.key && Prism::StringNode===pair.value}
  key=assignment.name.to_s
  deps<<key
  entries=prior.merge(hash.elements.to_h{|e|[e.key.unescaped,e.value.unescaped]})
  table[key]={entries:,line:assignment.location.start_line,deps:,active:!held.intersect?(deps)}
end
raise unless table.size==4
sig=File.read("tmp/pre288-vote.rbs")
table.each do |name,row|
  next unless row[:active]
  sig.sub!(/^  #{name}: untyped$/, "  #{name}: ::Hash[::String, ::String]") or raise
end
getter=table.select{|k,_|k.start_with?("ALL_")}.values.all?{|r|r[:active]} && !held.include?("core_index")
sig.sub!("def reason_text: () ?{ (?) -> untyped } -> untyped","def reason_text: () ?{ (?) -> untyped } -> ::String?") if getter
evidence=[]
%w[stories comments].each do |slug|
  path="app/controllers/#{slug}_controller.rb"
  source=src.fetch(path)
  d=Prism.parse(source).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:flag}
  guard=d.body.body[1]
  key=slug=="stories" ? "STORY_REASONS" : "COMMENT_REASONS"
  raise unless guard.predicate.slice=="!Vote::#{key}[params[:reason]]" && Prism::ReturnNode===guard.statements.body.first
  vote=d.body.body.find{|n|Prism::CallNode===n && n.name==:on}
  val=vote.arguments.arguments.first.elements.find{|n|n.key.unescaped=="reason"}.value
  raise unless val.slice=="params[:reason]"
  deps=table.fetch(key)[:deps]+%w[core_index ordinary_keys stable_reason closed_vote_entries no_forward_changes]
  active=!held.intersect?(deps)
  evidence<<{path:,key:,guard:guard.location.start_line,read:val.location.start_line,deps:,active:}
end
calls=[]
src.each do |path,body|
  next unless body.include?("Vote")
  Prism.parse(body).value.breadth_first_search do |n|
    if Prism::CallNode===n && n.receiver&.slice=="Vote" && n.name==:on
      args=n.arguments.arguments
      raise unless args.one? && Prism::KeywordHashNode===args.first && !n.block
      keys=args.first.elements.map{|e| e.key.unescaped}
      calls<<[path,n.location.start_line,keys]
    end
    false
  end
end
raise unless calls.size==7 && calls.select{|_,_,keys|keys.include?("reason")}.map{|p,l,_|[p,l]}.sort==evidence.map{|e|[e[:path],e[:read]]}.sort
if evidence.all?{|e|e[:active]}
  changes=0
  sig.gsub!(/^(  def self\.on: | +\| )\(vote: ::Integer, user: ::User, \?reason: untyped,/){|line|changes+=1;line.sub("?reason: untyped","?reason: ::String?")}
  raise unless changes==3
end
File.write("#{root}/sig/sigfactory/vote.rbs",sig)
File.write("#{root}/reasons288-proof.json",JSON.pretty_generate({pins:,table:,getter:,calls:,evidence:}))
