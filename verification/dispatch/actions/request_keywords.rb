require_relative "forward_exit"
root,prefix,saved,prior,dest=ARGV
raise if File.exist?(dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
FileUtils.cp_r(prior,dest)
rows=[]
JSON.parse(File.read(prefix+".json")).each do |r|
  next unless r["match"] && r["hosts"]==[r["owner"]]
  file="#{dest}/#{r["file"]}"
  next unless File.file?(file)
  text=File.read(file)
  next unless text.include?("private def #{r['name']}:")
  source=File.binread("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(source)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
  tree=Prism.parse(source).value
  fn=all(tree,Prism::DefNode).find { _1.name_loc.start_offset==r["byte"] }
  next unless fn.parameters && !fn.parameters.keywords.empty?
  calls=all(tree,Prism::CallNode).select { _1.name==fn.name }
  next if calls.empty? || calls.any? { _1.receiver || _1.block }
  fn.parameters.keywords.each do |arg|
    next unless Prism::OptionalKeywordParameterNode===arg && Prism::NilNode===arg.value
    entries=calls.map do |call|
      kw=call.arguments&.arguments&.last
      next unless Prism::KeywordHashNode===kw && kw.elements.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key }
      pairs=kw.elements.select { _1.key.unescaped==arg.name.to_s }
      next unless pairs.one?
      input=pairs.first.value
      next unless Prism::CallNode===input && input.receiver&.slice=="params" && input.name==:[] && input.arguments&.arguments&.one? &&
        Prism::SymbolNode===input.arguments.arguments.first && !input.block
      {call:call.message_loc.start_offset,source:input.slice}
    end
    next if entries.include?(nil) || ENV["REQUEST"]!="structured"
    next unless text.sub!(/^(  private def #{fn.name}: .*?\?#{arg.name}: )untyped\b/) { "#{$1}::sf_request_input" }
    rows<<r.slice("name","owner","sha","path","byte").merge(entries:,arg:arg.name,position:arg.location.start_offset)
  end
  RBS::Parser.parse_signature(text)
  File.write(file,text)
end
unless rows.empty?
  file="#{dest}/request_input.rbs"
  raise if File.exist?(file)
  decl="type sf_request_input = nil | bool | ::Integer | ::Float | ::String | ::ActionController::Parameters | ::Array[::sf_request_input]\n"
  RBS::Parser.parse_signature(decl)
  File.write(file,decl)
end
p rows.map { _1.values_at("owner","name",:arg,:entries) }
File.write(dest+".json",JSON.pretty_generate({rows:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  assumptions:["only indexed private calls and nil defaults, standard params lookup",
    "ordinary JSON and URL encoded requests without uploads, date conversion, custom parsing or mutation",
    "no assertion that every received value is a valid query bind"]}))
