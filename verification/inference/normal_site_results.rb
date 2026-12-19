# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")
app,base,sites,out = ARGV
raise if File.exist?(out)
FileUtils.cp_r(base,out)
before = Inventory.measure(app,"#{base}/sig")
links = JSON.parse(File.read(sites)).fetch("links")
changes = before.filter_map do |r|
  next unless r[:decl]&.end_with?("-> untyped")
  body = r[:node].body
  next unless Prism::StatementsNode === body && body.body.one? && Prism::CallNode === body.body.first
  node = body.body.first
  direct = links.select do |link|
    path,a,b,selector = link.fetch("id")
    l = node.location
    link["source"]["sha"] == r[:sha] && path == r[:path] && selector == node.name.to_s &&
      a.values_at("line","column") == [l.start_line,l.start_character_column] &&
      b.values_at("line","column") == [l.end_line,l.end_character_column]
  end
  next unless direct.one?
  value = direct.first.fetch("result")
  next unless Inventory.concrete?(value)
  next if node.safe_navigation? && !value.end_with?("?")
  file = "#{out}/sig/#{r[:file]}"
  text = File.read(file)
  decl = r[:decl].delete_suffix("untyped")+value
  raise unless text.scan(r[:decl]).one? && text.sub!(r[:decl],decl)
  RBS::Parser.parse_signature(text)
  File.write(file,text)
  {decl:,direct:}
end
p changes.map { _1[:decl] }
p Inventory.summary(Inventory.measure(app,"#{out}/sig"))
File.write("#{out}/normal.json",JSON.pretty_generate({verified:false,changes:,site_digest:Digest::SHA256.file(sites).hexdigest}))
