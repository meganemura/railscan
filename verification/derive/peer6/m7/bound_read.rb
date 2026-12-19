require_relative "forward_catalog"
snap,replay,linear,branch,out = ARGV
origins,(pool,qs) = JSON.parse(pin("#{snap}/snapshot.origin","365c3c4cdb4bce02c0ec7f08aa286a7762c4f467f77579b4e2d28f015a2984e4"))
_,(rows,reads) = JSON.parse(pin(replay,"1c250bb455d922aed3c329563d91b7a5e26e880bd75b3eed866d9386fd27c347"))
cases = JSON.parse(pin(linear,"2ab2d54be5158885031e70b41e72ce81c0b8b4b7e59682cb9ddf78aeedc2cb4c"))
special = JSON.parse(pin(branch,"490445562cf754eea047854054e464702785a10509999537e75da1deb93602ed"))
exits = JSON.parse(pin("#{snap}/exits.json","0f2699407511a83840d28c7923c5a1ca5e7d6833dbde7d8a745350ab1acdb9a0"))
raise unless origins.size==34 && qs.size==483 && rows.size==1501
methods = origins.each_with_index.map do |o,i|
  key,profile = exits.fetch(i)
  raise unless profile==o.values_at("owner","name","original","digest","line")
  rule = case key
  when "::BooksHelper#can_edit?" then {branch:{body:special[0]}}
  when "::SearchesHelper#highlight_searched_content" then {branch:{body:special[1]}}
  else {linear:{body:cases.fetch(i)}}
  end
  {source:o,rule:}
end
entries = rows.zip(reads.first).map do |r,e|
  tags = []
  if q = r["query"]
    raise unless qs.include?(q) && e==r["candidate"] && e["branches"].one? &&
      JSON.parse(e["key"])[1]==origins.fetch(q["methodId"])["name"]
    t = RBS::Parser.parse_method_type(e["branches"].first).type.return_type.to_s
    tags = case t.delete_suffix("?")
    when "::String" then %w[text safe]
    when "::ActiveSupport::SafeBuffer" then %w[safe]
    when "bool" then %w[bool]
    else raise t
    end
    tags << "nil" if t.end_with?("?")
  end
  {proj:r,tags:}
end
Dir.mkdir(out)
good = {origins:,pool:,methods:,rows:entries,decoded:reads.first}
file = "#{out}/certificate.json"
File.write(file,JSON.generate(good))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/BoundRead.lean",file)
raise log[0,400] unless ok.success? && JSON.parse(log.lines.last)
puts log
mutants = {
  stale: ->(c){c["pool"].first["source"]["line"]+=1},
  redirect: ->(c){c["methods"].rotate!},
  missing: ->(c){c["decoded"].pop},
  nil: ->(c){c["rows"].find{|r|r["tags"].include?("nil")}["tags"].delete("nil")},
  jump: ->(c){b=c["methods"].first["rule"]["linear"]["body"];b["ops"].insert(b["ops"].index("leave"),"marker")},
  unknown: ->(c){c["methods"].find{|m|m["rule"]["branch"]}["rule"]["branch"]["body"]["env"].clear}
}
mutants.each do |name,edit|
  c = JSON.load_file(file)
  edit.call(c)
  temp = "#{out}/negative.json"
  File.write(temp,JSON.generate(c))
  log,ok = Open3.capture2e("lean","--run","#{__dir__}/BoundRead.lean",temp)
  raise name.to_s unless ok.success? && JSON.parse(log.lines.last)==false
  p name
end
