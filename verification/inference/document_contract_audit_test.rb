require_relative "document_contract_audit"
require "tmpdir"
require "fileutils"
app,dir,ledger,bad,bad_ledger = ARGV
rows = DocumentContractAudit.audit(app,dir,ledger)
raise unless rows.one? && rows.first.last=="conditional JSON.parse"
Dir.mktmpdir do |tmp|
  FileUtils.cp(File.join(dir,"document_value.rbs"),tmp)
  FileUtils.cp(bad,tmp)
  result = DocumentContractAudit.audit(app,tmp,bad_ledger)
  p result
  raise unless result.count { _1.last=="hold" }==2
  File.write(File.join(tmp,"nested.rbs"),"type test_alias = ::Array[::document_value]\n")
  raise unless DocumentContractAudit.audit(app,tmp,bad_ledger).count { _1.last=="hold" }==3
end
