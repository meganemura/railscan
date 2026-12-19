require "json"
require "prism"
require "digest"
require "rbs"
base,out,report=ARGV
held=ENV.fetch("HOLD","").split(",")
rows=[]
edits={}
JSON.parse(File.read(report))["files"].each do |file|
  path=file["path"]
  next unless file["kind"]=="ruby"
  tree=nil
  file["calls"].each do |c|
    next unless c["method_name"]=="pluck" && c["arguments"].size==2 && c["method_decls"]&.one?
    next unless c["method_decls"].first =~ /\A::(\w+)(\.pluck|::ActiveRecord_Relation#pluck)\z/
    model,kind=$1,$2
    tree||=Prism.parse_file("#{out}/#{path}").value
    n=tree.breadth_first_search{|x|Prism::CallNode===x && x.name==:pluck && x.location.start_line==c["start"]["line"] && x.location.start_column==c["start"]["column"]}
    next unless n && n.arguments.arguments.all?{|a|Prism::SymbolNode===a}
    keys=n.arguments.arguments.map(&:unescaped)
    stem=model.gsub(/([a-z])([A-Z])/,'\1_\2').downcase
    sig=edits[stem]||=File.read("#{base}/#{stem}.rbs")
    owner=kind==".pluck" ? model : "#{model}::ActiveRecord_Relation"
    method=kind==".pluck" ? "self.pluck" : "pluck"
    body=sig.split(/^class ::#{owner}(?: |$)/).fetch(1).split(/^end$/).first
    block=body[/^  def #{Regexp.escape(method)}: .*\n(?: +\| .*\n)*/]
    types=keys.map do |key|
      block.lines.filter_map do |l|
        next unless l =~ /\((:[\w: |]+) column\) -> ::Array\[(::[\w:]+\??)\]$/
        $2 if $1.split(" | ").include?(":"+key)
      end.uniq.then{|a|raise unless a.one?;a.first}
    end
    deps=["standard_pluck","closed_query","no_loaded_mutation","no_joins","sync_query",model]+keys.map{|k|"#{model}.#{k}"}
    active=(deps&held).empty?
    head="  def #{method}: "
    decl="(:#{keys.join(", :")}) -> ::Array[[#{types.join(", ")}]]"
    at=sig.index(/^class ::#{owner}(?: |$)/)
    offset=sig.index(block,at)
    sig[offset,block.size]=block.sub(head,head+decl+"\n    | ") if active
    wrapper=tree.breadth_first_search do |d|
      Prism::DefNode===d && d.receiver&.slice=="self" && Prism::StatementsNode===d.body &&
        d.body.body.one? && d.body.body.first.slice==n.slice+".to_h" &&
        d.body.body.first.receiver.equal?(n)
    end
    result=nil
    if wrapper && kind==".pluck" && !n.receiver
      original="def self.#{wrapper.name}: () ?{ (?) -> untyped } -> ::Hash[untyped, untyped]"
      raise unless sig.scan(original).one?
      result="::Hash[#{types.join(", ")}]"
      sig.sub!(original,original.sub("::Hash[untyped, untyped]",result)) if active && !held.include?("standard_to_h")
    end
    rows<<{wrapper:wrapper&.name,result:,wrapper_active:!!result && active && !held.include?("standard_to_h"),path:,pos:c["start"],model:,keys:,types:,decl:,deps:,active:,sha:Digest::SHA256.file("#{out}/#{path}").hexdigest}
  end
end
edits.each{|stem,sig|RBS::Parser.parse_signature(sig);File.write("#{out}/sig/sigfactory/#{stem}.rbs",sig)}
File.write("#{out}/pluck-proof.json",JSON.pretty_generate({rows:,held:,verified:false}))
p rows.map{|r|r[:decl]}
