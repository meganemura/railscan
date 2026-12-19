require "sigfactory"
include Sigfactory
file="tmp/join4/root/.sigfactory/facts.json"
raise unless Digest::SHA256.file(file).hexdigest=="98b56131624d2367ed6e4dbc43ed4a76456ad798340d2df314cb432224c6465c"
doc=JSON.parse(File.read(file))
i=doc.fetch("inputs")
raise unless Inputs.digest_of(i.fetch("files"))==i.fetch("digest")
local=Inputs.read("verification/targets/lobsters",i.fetch("patterns"))
p [i["files"].size,local.files.size,(i["files"].to_a-local.files.to_a).map(&:first)]
Dir.glob("tmp/allbool/app/**/*.rb").each do |path|
  raise path unless Digest::SHA256.file(path).hexdigest==i["files"].fetch(path.delete_prefix("tmp/allbool/"))
end
# Ignore incompatible factory expansion templates only in this in-memory projection.
doc["expansions"]=nil
f=Facts.parse(JSON.generate(doc))
pure,readonly=Signatures.reader_declarations(f)
names=%w[Comment#user Domain#domain Invitation#created_at Invitation#user Story#score Story#user Vote#user_id]
p [f.models.size,names.reject{|id|readonly.include?("::#{id}")}]
File.write(ARGV.fetch(0),JSON.generate([pure.to_a,readonly.to_a,Signatures.column_writes(f).transform_values(&:to_a)]))
