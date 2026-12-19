require "json"
require "digest"
require "rbs"
root,inventory,out=ARGV
doc=JSON.parse(File.read(inventory))
raise unless Dir["#{root}/app/**/*.rb"].sort==doc.fetch("hashes").keys.sort
doc["hashes"].each{|path,hash|raise path unless Digest::SHA256.file(path).hexdigest==hash}
calls=doc["sites"].select{|s|s["callback"]}
raise unless calls.size==2 && calls.map{|s|s["entries"]}.uniq.one?
held=ENV.fetch("HOLD","")
edges=calls.flat_map do |site|
  site["entries"].flat_map do |entry|
    owner=entry.fetch("owner")
    sig="#{root}/sig/sigfactory/#{File.basename(entry["path"],".rb")}.rbs"
    lines=File.readlines(sig)
    raise unless lines.include?("class ::#{owner} < ::ApplicationRecord\n")
    declarations=RBS::Parser.parse_signature(lines.join).last.select{|d|RBS::AST::Declarations::Class===d && d.name.to_s=="::#{owner}"}
    raise unless declarations.one?
    readers=declarations.first.members.grep(RBS::AST::Members::MethodDefinition)
    entry["selectors"].map do |name|
      target="#{owner}##{name}"
      definitions=readers.select{|m|m.kind==:instance && m.name.to_s==name}
      match=definitions.map{|m|lines.fetch(m.location.start_line-1)}.grep(/^  (?:%a\{pure\} )?def #{Regexp.escape(name)}: \(\) -> ::String\??$/)
      reasons=[owner,"receivers:#{owner}",target,site["callback"],"lookup","entries"]
      {range:site["range"],entry:,callback:site["callback"],target:,declarations:match,
       active:definitions.one? && match.one? && !reasons.include?(held),dependencies:reasons}
    end
  end
end
selectors=edges.map{|e|e[:target].split("#").last}.uniq.sort
raise unless selectors.all?{|n|n.match?(/\A[a-z_]+\z/)}
file="sig/sigfactory/full_text_search.rbs"
s=File.read("#{root}/#{file}")
raise unless s.scan("*untyped cols").one?
# Changing the implementation of a reader does not change the names passed
# to the module factory. Losing an entry premise does.
closed=!(["entries"]+edges.map{|e|e[:entry]["owner"]}).include?(held)
s=s.sub("*untyped cols","*(#{selectors.map{|n|":"+n}.join(" | ")}) cols") if closed
RBS::Parser.parse_signature(s)
File.write("#{out}/#{file}.new",s)
File.rename("#{out}/#{file}.new","#{out}/#{file}")
p [closed,edges.count{|e|e[:active]},edges.size]
File.write("#{out}/fts.json",JSON.pretty_generate({edges:,held:,closed:,verified:false,inventory:Digest::SHA256.file(inventory).hexdigest,requires:doc["requires"]+%w[receiver_family_closed no_subclass_or_singleton_override stable_generated_reader persisted_reader_contract]}))
