require "prism"
require "digest"
require "json"
require "rbs"
out,base=ARGV
held=ENV.fetch("HOLD","").split(",")
rows=[]
Dir["#{out}/app/**/*.rb"].sort.each do |path|
  tree=Prism.parse_file(path).value
  tree.breadth_first_search do |node|
    next false unless Prism::DefNode===node && Prism::StatementsNode===node.body
    last=node.body.body.last
    next false unless Prism::ArrayNode===last && last.elements.size==2 && !node.breadth_first_search{|n|Prism::ReturnNode===n || Prism::SplatNode===n}
    file=File.basename(path,".rb")+".rbs"
    dest="#{out}/sig/sigfactory/#{file}"
    next false unless File.exist?(dest)
    original="#{base}/#{file}"
    File.write(original,File.read(dest)) unless File.exist?(original)
    sig=File.read(original)
    name=node.name
    deps=%w[stable_dispatch ordinary_arrays no_escaping_mutation]+[file]
    old=sig.lines.grep(/^  (?:private )?def (?:self\.)?#{name}: .* -> ::Array\[\w*:*\w+\]$/)
    next false unless old.one?
    elem=old.first[/ -> ::Array\[(.*)\]$/,1]
    if elem=="untyped"
      next false unless last.slice.match?(/\A\[(stories|topics)\.first\(Story::PER_PAGE\), \1\.size > Story::PER_PAGE\]\z/)
      model=last.elements.first.receiver.slice=="stories" ? "Story" : "Topic"
      rel=File.read("#{out}/sig/sigfactory/#{model.downcase}.rbs")
      raise unless %w[hydrate for_presentation].all?{|m|rel.include?("def #{m}: (*untyped, **untyped) -> ::#{model}::ActiveRecord_Relation")}
      deps+=%W[closed_#{model}_scope standard_relation_chain integer_page_size]
      type="[::Array[::#{model}], bool]"
    else
      deps<<"existing_element_contract"
      type="[#{elem}, #{elem}]"
    end
    active=(deps&held).empty?
    sig=sig.sub(old.first,old.first.sub(/::Array\[[^\]]*\]$/,type)) if active
    RBS::Parser.parse_signature(sig)
    File.write(dest,sig)
    rows<<{file:,name:,type:,deps:,active:,pin:Digest::SHA256.file(path).hexdigest}
    false
  end
end
File.write("#{out}/tuple-proof.json",JSON.pretty_generate({rows:,verified:false}))
p rows.map{|r|r[:name]}
