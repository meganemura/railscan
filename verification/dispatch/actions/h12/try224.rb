require "digest"
require "json"
require "prism"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
sig="#{root}/sig/sigfactory"
sources=%w[story user comment moderation nokogiri nil_class].to_h{|f|[f,File.read("tmp/pre224#{f}.rbs")]}
if ENV["AFTER_DOM"]=="1"
  %w[story nokogiri].each{|f|sources[f]=File.read("#{sig}/#{f}.rbs")}
end
rows=[]
rules=Hash.new{|h,k|h[k]={}}
JSON.parse(File.read("#{root}/strings223.json"))["files"].each do |file|
  calls=Array(file["calls"]).select{|c|c["method_name"]=="try"}
  next if calls.empty?
  src=File.read("#{root}/#{file["path"]}")
  stack=[Prism.parse(src).value]
  while n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && n.name==:try && !n.block && n.arguments&.arguments&.one?
    arg=n.arguments.arguments.first
    next unless Prism::SymbolNode===arg && arg.unescaped.match?(/\A[a-z_]+\??\z/)
    sites=calls.select{|c|c["start"]=={"line"=>n.location.start_line,"column"=>n.location.start_column} && c["end"]=={"line"=>n.location.end_line,"column"=>n.location.end_column}}
    next unless sites.one?
    call=sites.first
    next unless Array(call["method_decls"]).include?("::ActiveSupport::Tryable#try")
    owner=call["receiver_type"].delete_prefix("(").delete_suffix(")").delete_suffix(" | nil")
    f=owner=="::Nokogiri::XML::Node" ? "nokogiri" : owner.delete_prefix("::").downcase
    next unless sources.key?(f)
    header=f=="nokogiri" ? "class Node" : "class #{owner} < ::ApplicationRecord"
    next unless sources[f].include?(header+"\n")
    chunk=sources[f].split(header+"\n",2).last.split(/^end$/,2).first
    type=chunk[/^ +(?:%a\{pure\} )?def #{Regexp.escape(arg.unescaped)}: \(\)(?: \?\{ .*? \})? -> ([^\n]+)$/,1]
    next unless type && !type.include?("untyped")
    deps=["try_dispatch","stable_#{owner}","public_#{arg.unescaped}","no_override","respond_to_public","ordinary_instances"]
    active=!held.intersect?(deps)
    rows<<{path:file["path"],pin:Digest::SHA256.hexdigest(src),site:call["start"],owner:,name:arg.unescaped,type:,deps:,active:}
    rules[[f,header]][arg.unescaped]=type if active
  end
end
rules.each do |(f,header),methods|
  lines=methods.map{|name,type|"(:#{name}) -> #{type}"}+["(*untyped, **untyped) ?{ (untyped) -> untyped } -> untyped"]
  raise unless sources[f].sub!(header+"\n",header+"\n  def try: "+lines.join("\n         | ")+"\n")
end
sources["nil_class"].sub!(/^(  def try: .* -> )untyped$/,'\1nil') unless held.intersect?(%w[try_dispatch standard_nil_try])
sources.each{|name,body|File.write("#{sig}/#{name}.rbs",body)}
File.write("#{root}/try224-proof.json",JSON.pretty_generate(rows))
p rows.map{|r|r.values_at(:owner,:name,:type)}
