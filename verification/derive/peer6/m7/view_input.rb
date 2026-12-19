require_relative "mint_replay"
require "open3"
root,ir,prior,out=ARGV
base=pin(prior,"30591e88f6222c0f159cd5c815115bfd1a4872c13963ba96f5580c1cfbba9ccc").lines
rows=JSON.parse(pin(ir,"e382a40651f558fe8fdf92e2767000cc8b0f3effc592a1951d01f2c286d25142"))
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
names=%w[qr_code_image web_share_button button_to_copy_to_clipboard]
hits=[]
Dir.glob("#{root}/app/**/*.{rb,erb}").sort.each do |file|
  path=file.delete_prefix("#{root}/")
  File.readlines(file).each_with_index do |line,i|
    next unless line.match?(/\b(qr_code_image|web_share_button|button_to_copy_to_clipboard|QrCodeLink)\b/)
    raise path unless pins.key?(path)
    next unless path.end_with?(".erb")
    expr=line[/<%=\s*(.*?)\s*%>/,1].delete_suffix(" do")
    call=Prism.parse(expr)
    raise expr unless call.success?
    node=call.value.statements.body.fetch(0)
    args=node.arguments.arguments
    raise expr unless names.include?(node.name.to_s) && !node.receiver
    if args.first.slice=="@api_token.raw_token"
      raise unless node.name==:button_to_copy_to_clipboard
    else
      raise unless %w[url public_url].include?(args.first.slice)
      before=File.readlines(file).take(i)
      raise unless before.grep(/\b#{args.first.slice}\s*=/).one? &&
        before.any?{|l|l.match?(/<% #{args.first.slice} = (book_slug|session_transfer|join)_url\(/)}
    end
    raise unless args.size==(node.name==:web_share_button ? 3 : 1) &&
      args.drop(1).all?{|a|Prism::StringNode===a}
    hits<<[path,i+1,node.name,args.map(&:slice)]
  end
end
raise unless hits.map{|h|h[2]}.tally=={qr_code_image:3,web_share_button:3,button_to_copy_to_clipboard:4}
sites={}
{"app/models/qr_code_link.rb"=>[836,838,840,842],"app/helpers/invitations_helper.rb"=>[350],
 "app/controllers/users_controller.rb"=>[938]}.each do |p,ids|
  tree=Prism.parse_file("#{root}/#{p}")
  raise unless tree.success?
  stack=[tree.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::DefNode===n
    i=ids.find{|id|base[id-1].split("\t")[2]==n.name.to_s}
    next unless i
    a=MintReplay.new(pins.fetch(p))
    a.match(n.body,rows.find{|r|r["line"]==i}.fetch("expr"))
    sites[i]=a.keys
  end
end
raise unless sites.size==6
log,ok=Open3.capture2e("lean",File.join(__dir__,"ViewInput.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
Dir.mkdir(out)
string="::String"
rules={348=>[string,[:tag]],349=>["::String?",[:routes,83]],350=>[string,[:image]],
351=>[string,[:routes]],352=>[string,[:tag]],353=>[string,[:templates]],354=>[string,[:templates]],
355=>[string,[:routes]],837=>[string,[351,:issuer,:codec]],838=>[string,[:generate,843]],
839=>[string,[837,:frame]],841=>[string,[:route_id]],842=>[string,[:key_generator]],
938=>['{ role: ("member" | "administrator") }',[:membership]]}
raise unless base[82].end_with?("\t::String?\n") && base[842].end_with?("\t::ActiveSupport::MessageVerifier\n")
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,hits:hits,sites:sites,rules:rules,requires:[
  "ERB calls complete, helper binding, route URLs return String and no rebinding",
  "path id String dominates other request keys","ordinary Rails image_tag, tag.button, key_generator and MessageVerifier",
  "all decoded payloads originate from the observed URL helper; serializer preserves text",
  "no other writes after initialization","presence_in returns nil or a literal member under standard request equality"
]}))
[nil,:issuer,:routes,:tag,:membership].each do |cut|
  slots=base.dup
  kept={}
  rules.each do |i,(ty,deps)|
    next if deps.include?(cut) || deps.any?{|d|rules.key?(d) && !kept[d]}
    raise unless slots[i-1].end_with?("\tuntyped\n")
    slots[i-1]=slots[i-1].sub(/untyped$/,ty)
    kept[i]=ty
  end
  # Block protocols and constructor return are outside this inventory.
  forms={350=>[351],838=>[],839=>[],840=>[841],842=>[],938=>[]}
  sigs=[]
  forms.each do |ret,args|
    next unless (kept[ret] || ret==840) && args.all?{|i|kept[i]}
    o,s,m,k,t=slots[ret-1].chomp.split("\t")
    raise unless k=="return" && t!="untyped"
    sigs<<[o,s=="true" ? :singleton : :instance,m,ret==938 ? :private : nil,"(#{args.map{|i|kept[i]}.join(', ')}) -> #{t}"]
  end
  path="#{out}/#{cut||'all'}"
  File.write("#{path}.tsv",slots.join)
  text=sigs.group_by(&:first).map do |o,ms|
    body=ms.map{|_,s,m,v,t|"  #{'private ' if v}def #{'self.' if s==:singleton}#{m}: #{t}\n"}.join
    "#{o=='::InvitationsHelper' ? 'module' : 'class'} #{o}\n#{body}end\n"
  end.join
  File.write("#{path}.rbs",text)
  read=RBS::Parser.parse_signature(File.read("#{path}.rbs")).last.flat_map do |decl|
    decl.members.map do |f|
      raise unless f.overloads.one?
      [decl.name.to_s,f.kind,f.name.to_s,f.visibility,f.overloads.first.method_type]
    end
  end
  raise unless read==sigs.map{|*a,t|a+[RBS::Parser.parse_method_type(t)]}
  [false,true].each do |strict|
    data=slots.drop(1).map{|l|l.chomp.split("\t")}
    unknown=->(r){strict ? r.last.include?("untyped") : r.last=="untyped"}
    p [cut,strict,sigs.size,data.size-data.count(&unknown),data.group_by{|l|l.take(3)}.values.map{|g|g.map(&unknown).uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
  end
end
__END__
c77d3a05fcb43218e8f0aaef3205d1f5c7cf6bbbe0bb3f52f411430515c0b15e  config/routes.rb
189228f7e5172129c3e739c3ad7c5a74ecb468647a6956f16c57143909deaec9  app/models/qr_code_link.rb
a0f52b776526076296cb8a3a47b0cbdfbe00be3b0bda9a5e9ed702805d177a22  app/controllers/qr_code_controller.rb
2e7b5ea90a604ea74fb213e6e0519f9a7679379f231b9db8c19e53c311d094be  app/controllers/users_controller.rb
cd97cd7518f51bb476dc2d6412b7a66139eddf0a972618885f4c5416b133b87d  app/helpers/invitations_helper.rb
e7a90f2d29eedb1037aeb41b21687c983ec2665ae1c54c312b912d9fd974e569  app/views/users/_invite.html.erb
f3ac3e558761c53cac8b648e1422c45f9a2aedc46b838853582424d7505b31e2  app/views/users/_transfer.html.erb
d2e92f80fb227eb10e588dd610b2f3ebaa157ef066f92b33083102f59e8f4a3c  app/views/users/api_tokens/create.html.erb
d77f0c9515765885fc2e17a866e1d7fde013e0361710e72e545894c27e14a605  app/views/books/publications/_publication.html.erb
