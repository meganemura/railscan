# frozen_string_literal: true
require "digest"
require "json"
require "fileutils"

root, rows, ledger, out = ARGV
data = JSON.parse(File.read(ledger))
raise if File.exist?(out)
FileUtils.mkdir_p(out)
File.foreach(rows) do |line|
  row = JSON.parse(line)
  proof = row["observation"]
  next unless proof && proof["status"] == "conditional"
  path = row.fetch("path")
  raise unless Digest::SHA256.file(File.join(root,path)).hexdigest == row.fetch("sha")
  owner = row.fetch("owner").delete_prefix("::")
  name = row.fetch("name")
  rel = path.delete_prefix("app/controllers/").delete_prefix("concerns/").sub(/\.rb\z/,".rbs")
  dst = File.join(out,rel)
  original = File.join(root,"sig/sigfactory",rel)
  next unless File.file?(original)
  text = File.read(File.exist?(dst) ? dst : original)
  next unless text.lines.grep(/^(?:class|module) /).one? && text.start_with?("# Generated") &&
    text.match?(/^(?:class|module) ::#{Regexp.escape(owner)}(?: |$)/)
  matches = text.lines.grep(/^  (?:private )?def #{Regexp.escape(name)}: \([^()]*\) \?\{ \(\?\) -> untyped \} -> untyped$/)
  next unless matches.one?
  old = matches.first.chomp
  next if text.match?(/^#{Regexp.escape(old)}\n +\|/)
  fresh = old.sub(/untyped\z/,proof.fetch("result"))
  FileUtils.mkdir_p(File.dirname(dst))
  File.write(dst,text.sub(/^#{Regexp.escape(old)}$/,fresh))
  helpers = proof.fetch("parts",[]).filter_map { _1["helper"] }.uniq
  proof.fetch("parts",[]).each do |part|
    send = part.dig("evidence","send")
    helpers << send if send && data["evidence"].any? { _1["key"] == [owner,"instance",send] }
  end
  helpers.uniq!
  row["edges"] = helpers.map { |h| {"dispatch"=>[owner,"instance",h]} }
  data["evidence"] << {key:[owner,"instance",name],boot:data.fetch("boot"),
    before:old,after:fresh,origin:row}
  p [owner,name,fresh]
end
File.write(out+".json",JSON.generate(data))
