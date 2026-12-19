require_relative "forward_catalog"
app,base,out=ARGV
src=pin("#{app}/app/models/oauth/client.rb","7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890")
raise unless src.include?("redirect_uris: redirect_uris,") && src.include?("}.compact")
old=" redirect_uris: ::oauth_json_value,"
fresh=" ?redirect_uris: ::oauth_json_value,"
rows=JSON.parse(pin("#{base}/decoded.json","45442b25d8cb85ba5c7f76bc2a077d1599d4414e8036325a360566c3083461c7"))
r=rows.fetch(540)
raise unless r["key"]==["::Oauth::Client","false","registration_response","return"]
cert=JSON.parse(File.read("#{base}/certificate.json"))
raise unless cert.first==cert.last
entry=cert.first.select{|e|JSON.parse(e["key"])==[r["path"],*r["key"].take(3)]}
raise unless entry.one? && entry.first["branches"].one?
sig=entry.first["branches"].first
raise unless sig.end_with?(r["type"]) && sig.include?(old)
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
path="#{out}/sig/#{r["path"]}"
bytes=File.read(path)
raise unless bytes.scan(sig).one?
File.write(path,bytes.sub(sig,sig.sub(old,fresh)))
entry.first["branches"]=[sig.sub(old,fresh)]
member=catalog(out).fetch("::Oauth::Client#registration_response")[1]
actual=branches(member)
raise unless actual==entry.first["branches"]
r["type"]=r.fetch("type").sub(old,fresh)
r["decoded"]=member.overloads.first.method_type.type.return_type.to_s
raise unless r["decoded"]==r["type"]
row=cert.last.find{|e|e["key"]==entry.first["key"]}
row["branches"]=actual
File.write("#{out}/certificate.json",JSON.generate(cert))
File.write("#{out}/decoded.json",JSON.generate(rows))
FileUtils.cp("#{__dir__}/DatedDocument.lean",out)
Dir.chdir(out) do
  abort unless system("lean","-o","DatedDocument.olean","DatedDocument.lean")
  abort unless system({"LEAN_PATH"=>Dir.pwd},"lean","#{__dir__}/CompactJson.lean")
end
