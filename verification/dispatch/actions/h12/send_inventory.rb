require "prism"
require "json"
require "digest"
root,out=ARGV
sites=[]
joins=[]
hashes={}
Dir["#{root}/app/**/*.rb"].sort.each do |path|
  hashes[path]=Digest::SHA256.file(path).hexdigest
  tree=Prism.parse_file(path)
  raise path unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && [:send,:public_send,:__send__].include?(n.name)
      sites<<{path:,line:n.location.start_line,range:[n.location.start_offset,n.location.end_offset],expr:n.slice,closed:false}
    end
    false
  end
  tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
    next unless Prism::StatementsNode===klass.body
    klass.body.body.grep(Prism::CallNode).each do |call|
      next unless call.name==:include && call.arguments&.arguments&.one?
      arg=call.arguments.arguments.first
      next unless Prism::CallNode===arg && arg.name==:[] && arg.receiver&.slice=="FullTextSearch"
      args=arg.arguments.arguments
      raise path unless args.all?{|e|Prism::SymbolNode===e}
      joins<<{owner:klass.constant_path.slice,selectors:args.map(&:unescaped),path:,line:call.location.start_line}
    end
  end
end
pins={"full_text_search"=>"2e925c93ae64ee424926fcb0cfe289a11e7af7aef28c306d8ccec830ce7c3a0d","comment"=>"6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020","story"=>"5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa"}
sites.each do |site|
  path=site[:path]
  model=File.basename(path,".rb")
  next unless pins[model]==hashes[path]
  if model=="full_text_search"
    site.merge!(entries:joins,callback:{11=>"after_create",24=>"after_update if any saved change"}.fetch(site[:line]))
  elsif site[:expr]=="send(k)"
    node=Prism.parse_file(path).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:as_json}
    keys=node.body.body.first.value
    site.merge!(symbols:keys.elements.grep(Prism::SymbolNode).map(&:unescaped).uniq)
  elsif site[:expr]=="send(k.values.first)"
    site.merge!(unknown:model=="story" ? "options[:with_comments] may be any Symbol" : "requires nonsymbol contracts for computed fields")
  end
end
p [hashes.size,sites.size,sites.map{|s|s[:expr]},joins]
File.write(out,JSON.pretty_generate({hashes:,sites:,requires:%w[stable_lookup closed_includes callback_receiver_identity no_column_array_mutation no_keys_mutation]}))
