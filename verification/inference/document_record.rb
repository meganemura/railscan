# frozen_string_literal: true
require_relative "document_flow"

module DocumentRecord
  module_function
  def infer(fn)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size==7
    guard,map,filter,read,reject,extra,record = fn.body.body
    arg = fn.parameters.requireds.first.name
    return unless guard.slice=="return unless #{arg}.is_a?(Hash)"
    return unless [map,filter,read,extra].all? { Prism::LocalVariableWriteNode === _1 }
    list,key,opt = [map,read,extra].map(&:name)
    return unless [arg,list,key,opt].uniq.size==4 && filter.name==list
    return unless map.value.slice.match?(/\AArray\(#{arg}\["\w+"\] \|\| #{arg}\["\w+"\]\)\.map \{ \|(\w+)\| \1\.to_s\.strip\.downcase \}\z/)
    return unless filter.value.slice.match?(/\A#{list}\.select \{ \|(\w+)\| \1\.match\?\(\w+\) \}\z/)
    callee = read.value.slice[/\A(\w+)\(#{arg}\["\w+"\]\)\z/,1] or return
    return unless Prism::IfNode === reject && !reject.subsequent &&
      reject.predicate.slice=="#{list}.empty? || #{key}.nil?" && reject.statements.body.last.slice=="return"
    return unless extra.value.slice.match?(/\A#{arg}\["\w+"\]\z/) && Prism::HashNode === record
    fields = {}
    record.elements.each do |assoc|
      return unless Prism::AssocNode === assoc && Prism::SymbolNode === assoc.key
      label = assoc.key.unescaped
      return if fields.key?(label) || !label.match?(/\A[a-z_]\w*\z/)
      fields[label] = case assoc.value.slice
      when list.to_s then "::Array[::String]"
      when key.to_s, /\A#{arg}\["\w+"\]\.to_s\.presence \|\| #{list}\.first\z/ then "::String"
      when "#{opt}.nil? ? nil : Array(#{opt}).map(&:to_s)" then "::Array[::String]?"
      else return
      end
    end
    [callee,fields]
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,proof,rel,out = ARGV
  d = JSON.parse(File.read(ledger))
  images = JSON.parse(File.read(proof))
  raise unless images["ledger"]==Digest::SHA256.file(ledger).hexdigest
  sig = File.read(File.join(dir,rel))
  row = d["evidence"].find { |e| e.dig("origin","document_flow","chain")&.last==e["key"].last } or raise
  owner,_,name = row["key"]
  raise unless sig.lines.include?("class ::#{owner}\n")
  path = row["origin"]["document_flow"]["path"]
  src = File.read(File.join(app,path))
  raise unless Digest::SHA256.hexdigest(src)==d["sources"][path]
  tree = Prism.parse(src)
  raise unless tree.success?
  cls = tree.value.statements.body.first
  defs = cls.body.body.grep(Prism::SingletonClassNode).select { Prism::SelfNode === _1.expression }
    .flat_map { _1.body.body.grep(Prism::DefNode) }
  fn = defs.find { _1.name.to_s==name } or raise
  callee,fields = DocumentRecord.infer(fn)
  raise unless fields && sig.lines.one? { _1.include?("def self.#{callee}:") && _1.end_with?(" -> (::String | nil)\n") }
  sites = images["sites"].select { _1["key"]==row["key"] }
  raise unless sites.size==2
  old = row["after"]
  raise unless sig.lines.count(old+"\n")==1 && old.end_with?(" -> untyped")
  fresh = old.delete_suffix("untyped")+"{ "+fields.map { |k,v| "#{k}: #{v}" }.join(", ")+" }?"
  row["after"] = fresh
  row["origin"]["record"] = {sites:,callee:,fields:,assumes:"normal String conversion, standard presence and select, nonempty list and nonnil contract result survive rejection, no mutation or nonlocal return from logger; revoke with input, lookup or guard changes"}
  puts fresh
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  File.write(File.join(out,rel),sig.sub(old,fresh))
  File.write(out+".json",JSON.generate(d))
end
