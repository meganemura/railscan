# frozen_string_literal: true
# Diagnostic experiment only. A host need not be a nominal self-bound of
# the concern it includes. Replay a private-method requirement separately.
require "json"
require "rbs"
require "fileutils"

base,mod,klass,out,mode,*names = ARGV
data = JSON.parse(File.read(base+".json"))
a,b = [mod,klass].map { File.read(File.join(base,_1)) }
owner,host = [a,b].map { RBS::Parser.parse_signature(_1).last.first.name.to_s }
bound = mode=="whole" ? host : owner+"::GeneratedHost"
raise unless a.lines[1].start_with?("module #{owner} : ") && b.include?("  include #{owner}\n")
files = {mod=>a.sub(a.lines[1],a.lines[1].chomp+", "+bound+"\n")}
unless mode=="whole"
  raise if names.empty? || names.uniq!=names
  proof = data.fetch("evidence")
  defs = names.map do |n|
    entries = proof.select { _1["key"]==[host.delete_prefix("::"),"instance",n] }
    raise unless entries.one?
    line = entries.first["after"]
    raise unless b.lines.count(line+"\n")==1 && line.start_with?("  private def #{n}: () ")
    line+"\n"
  end
  files[mod] += "\nmodule #{bound}\n"+defs.join+"end\n"
  if mode=="witness"
    files[klass] = b.sub("  include #{owner}\n","  include #{bound}\n  include #{owner}\n")
  else
    raise unless mode=="requirement"
  end
end
raise if File.exist?(out)
files.each do |rel,src|
  RBS::Parser.parse_signature(src)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),src)
end
File.write(out+".json",JSON.generate(data.merge(host_probe:{owner:,host:,mode:,names:,
  conditional:"synthetic private capability of the sole boot host; diagnostic experiment only, never count as a runtime ancestor or new method"})))
