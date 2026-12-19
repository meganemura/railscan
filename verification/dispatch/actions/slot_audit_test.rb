require_relative "slot_audit"
require "tmpdir"
require "fileutils"

def reject(pattern)
  yield
rescue StandardError => ex
  raise unless pattern.match?(ex.message)
else
  raise "accepted invalid audit: #{pattern}"
end

root,saved,index,stage,run,wrong=ARGV
dir=Dir.mktmpdir
begin
  audit=SlotAudit.new(root,saved,index)
  audit.stage("input",stage)
  audit.link_checker(run)
  reject(/checker RBS mismatch/) { audit.link_checker(wrong) }
  rows=JSON.parse(File.read(index))
  test="#{dir}/index"
  [[rows.drop(1),/source\/index/],[rows+[rows.first],/duplicate/],
   [rows.drop(1)+[rows.first.merge("byte"=>rows.first["byte"]+1)],/source\/index/]].each do |items,reason|
    File.write(test,JSON.generate(items))
    reject(reason) { SlotAudit.new(root,saved,test) }
  end
  copy="#{dir}/overlay"
  FileUtils.cp_r(stage,copy)
  evidence=JSON.parse(File.read(stage+".json"))
  FileUtils.cp(stage+"-slots.json",copy+"-slots.json")
  File.write(copy+".json",JSON.generate(evidence.merge("boot"=>"stale")))
  reject(/boot/) { SlotAudit.new(root,saved,index).stage("bad",copy) }
  FileUtils.cp(stage+".json",copy+".json")
  ledger=JSON.parse(File.read(stage+"-slots.json"))
  ledger.first["after"][0]="::Wrong"
  File.write(copy+"-slots.json",JSON.generate(ledger))
  reject(/ledger disagreement/) { SlotAudit.new(root,saved,index).stage("bad",copy) }
  File.write(copy+"-slots.json",JSON.generate(ledger.drop(1)))
  reject(/denominator/) { SlotAudit.new(root,saved,index).stage("bad",copy) }
  puts "7 rejected: wrong checker, missing definition, duplicate, shifted byte, boot, type, missing slot row"
ensure
  FileUtils.remove_entry(dir)
end
