# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")

# Introduce a product parameter only along the same self -> cached adapter
# -> constructor field -> reader -> unary construction path.
app,transport,out = ARGV
source = "#{transport}/operation/sig"
rows = Inventory.measure(app,source)
premise = JSON.parse(File.read("#{transport}/transport.json"))
raise unless premise["ledger"].one?
entry = premise["ledger"].first.fetch("entry")
owner,slot,sha = entry.fetch("v").values_at("owner","slot","source")
base,_,nested = owner.rpartition("::")
reader = entry.fetch("reader")
interface = entry.fetch("answer").match(/& ::(_\w+)\)/)[1]
find = lambda do |key|
  matches = rows.select { _1[:key] == key }
  raise unless matches.one? && matches.first[:sha] == sha
  matches.first
end
maker = find.call([base,:singleton,:[]])
raise unless maker[:decl] == entry["maker"] && maker[:params].one? && maker[:body] == "new(#{maker[:params].first})"
cache = rows.select { _1[:key].take(2) == [base,:singleton] && _1[:body]&.end_with?(" ||= #{nested}.new(self)") }
raise unless cache.one? && cache.first[:sha] == sha && cache.first[:params].empty?
memo = cache.first[:body].split.first
raise unless memo.match?(/\A@\w+\z/)
init = find.call([owner,:instance,:initialize])
raise unless init[:body].lines.map(&:strip) == ["#{slot} = #{entry['v']['arg']}", "super()"]
outputs = rows.select do |r|
  next unless r[:key].take(2) == [owner,:instance] && r[:params].one? && r[:sha] == sha
  arg = r[:params].first
  r[:body] == "#{arg}.nil? ? nil : #{reader}[Integer(#{arg})]" &&
    r[:types].first == "::Integer | nil" && r[:types].last == "#{base} | nil"
end
raise if outputs.empty?
Dir.mkdir(out)
FileUtils.cp_r(source,"#{out}/sig")
FileUtils.cp("#{transport}/operation/contexts.json",out)
def rewrite(path)
  text = File.read(path)
  yield text
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
rewrite("#{out}/sig/conditional_factory.rbs") do |t|
  raise unless t == "interface #{interface}\n  def []: ((::Integer)) -> (#{base})\nend\n"
  t.sub!(interface,"#{interface}[out Product < #{base}]")
  t.sub!("-> (#{base})","-> Product")
end
rewrite("#{out}/sig/#{init[:file]}") do |t|
  raise unless t.scan(entry["answer"]).size == 3
  t.gsub!(entry["answer"],entry["answer"].sub(interface,"#{interface}[Product]"))
  raise unless t.sub!("class #{owner} <","class #{owner}[Product < #{base}] <")
  outputs.each do |r|
    raise unless t.sub!(r[:decl],r[:decl].sub("-> (#{base} | nil)","-> Product?"))
  end
end
rewrite("#{out}/sig/#{maker[:file]}") do |t|
  raise unless t.sub!("self.#{memo}: (#{owner})?", "self.#{memo}: (#{owner}[instance])?")
  [[maker,base,"instance"],[cache.first,owner,"#{owner}[instance]"]].each do |r,old,new_type|
    raise unless r[:decl].end_with?("-> #{old}") && t.sub!(r[:decl],r[:decl].delete_suffix(old)+new_type)
  end
end
edges = [maker,cache.first,init,*outputs].map { _1.slice(:key,:path,:sha,:site,:body,:decl) }
File.write("#{out}/proof.json",JSON.pretty_generate({premise:,edges:,verified:false,
  assumes:"standard Class#new, per-class fresh cache, inherited factory returns instance of self, no mutation or incompatible overrides including external classes, standard Integer and nil?",
  revoke:"rebuild from original upon any source, ancestry, producer, signature or premise change"}))
