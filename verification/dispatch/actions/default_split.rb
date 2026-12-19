require_relative "forward_exit"
root,saved,prior,ledger,dest=ARGV
raise if File.exist?(dest)
evidence=JSON.parse(File.read(ledger))
raise unless evidence["boot"]==Digest::SHA256.file("#{saved}/full/facts.json").hexdigest
changes=evidence["changes"].select { |e| e["proof"].values.count { _1==["0"] }==2 }
raise unless changes.one?
row=changes.first
src=File.binread("#{root}/#{row["path"]}")
raise unless Digest::SHA256.hexdigest(src)==row["sha"]
tree=Prism.parse(src).value
fn=all(tree,Prism::DefNode).find { _1.name_loc.start_offset==row["byte"] }
defaults=fn.parameters.keywords.select { |k| Prism::OptionalKeywordParameterNode===k && row["proof"][k.name.to_s]==["0"] && k.value.slice=="0" }
raise unless defaults.size==2
calls=all(tree,Prism::CallNode).select { _1.name==fn.name }
raise unless calls.one? && calls.first.arguments.arguments.one?
kw=calls.first.arguments.arguments.first
raise unless Prism::KeywordHashNode===kw && kw.elements.all? { |e| Prism::AssocNode===e && Prism::SymbolNode===e.key &&
  defaults.none? { _1.name.to_s==e.key.unescaped } }
FileUtils.mkdir_p(dest)
%w[first second both literal].each do |variant|
  selected=case variant
  when "first" then defaults.take(1)
  when "second" then defaults.last(1)
  else defaults
  end
  out="#{dest}/#{variant}"
  FileUtils.cp_r(prior,out)
  file="#{out}/"+row["path"].delete_prefix("app/controllers/").sub(/\.rb$/,".rbs")
  text=File.read(file)
  line=text.lines.find { _1.start_with?("  private def #{fn.name}: ") }
  replacement=line.dup
  selected.each do |k|
    raise unless replacement.sub!("?#{k.name}: untyped","?#{k.name}: "+(variant=="literal" ? "0" : "::Integer"))
  end
  text.sub!(line,replacement)
  RBS::Parser.parse_signature(text)
  File.write(file,text)
  File.write(out+".json",JSON.pretty_generate({row:,selected:selected.map(&:name),replacement:,variant:,verified:false,
    assumptions:evidence["assumptions"],source:Digest::SHA256.file(ledger).hexdigest}))
end
