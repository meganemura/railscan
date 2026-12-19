require "json"
require "digest"
facts,ledger,dir=ARGV
proof=JSON.parse(File.read(ledger))
raise unless proof["hold"]==[] && proof["boot"]==Digest::SHA256.file(facts).hexdigest
proof["dependencies"].each { |f,id| raise f unless Digest::SHA256.file(dir+f).hexdigest==id }
pairs=JSON.parse(File.read(facts)).fetch("models").flat_map do |m|
  m.fetch("associations").filter_map do |a|
    [m.fetch("name"),a.fetch("name").delete_prefix("markdown_")] if
      a.fetch("name").start_with?("markdown_") && a["model"]=="ActionText::Markdown"
  end
end
page=dir+"/page.rbs"
raise unless pairs==[["Page","body"]] && File.read(page).include?("def body: () ?{ (?) -> untyped } -> ::ActionText::Markdown")
puts JSON.pretty_generate(ledger:Digest::SHA256.file(ledger).hexdigest,
  page:Digest::SHA256.file(page).hexdigest,site:[proof["edges"][1].first,32],
  entry:["Symbol","request_value"],reflection:pairs,matching_names:['"body"',":body"],
  candidates:["Page#body"],otherwise:"nil or exceptional exit before dispatch",
  requires:["complete loaded association table, no alternate reflection or reader override",
    "stable input and standard conversion; no non-interned input renders the matching suffix",
    "standard public_send and unchanged public reader"],verified:false,rename:false)
