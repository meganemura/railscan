# frozen_string_literal: true
# Four logs, one source variant: baseline Scarp and Steep, then both with projection.
require "json"
require "open3"
require "rbconfig"
raise "four logs" unless ARGV.size == 4
closed = {"closed"=>true,"open"=>false}.fetch(ENV.fetch("FORWARD"))
base,edge = ARGV.each_slice(2).map do |files|
  out,status = Open3.capture2(RbConfig.ruby,File.join(__dir__,"gateway_storage_counts.rb"),*files)
  raise "arm mismatch" unless status.success?
  JSON.parse(out.lines.fetch(0))
end
raise "baseline" unless base.first == edge.first && base.first["denominator"] == 23 && base.first["types"].empty?
before,after = [base.last,edge.last].map { _1.fetch("types") }
type = "::ActiveModel::Error"
key = "save.result"
raise "prior" unless before[key] == (closed ? "#{type} | bool" : nil)
raise "unexpected change" unless before.merge(key=>type) == after
raise "size" unless after.size == (closed ? 14 : 9)
proofs = ARGV.last(2).map do |file|
  File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }.select { _1.key?("target") }.each do |row|
    raise "wrong boot" unless row.fetch("boot") == edge.last["boot"]
    raise "wrong flow" unless row.fetch("result") == type && row.fetch("target") == "::ReportShelf#stash"
    lookup = row.fetch("coverage").fetch("observed")
    raise "missing lookup" unless lookup.fetch("ReportShelf").first == ["ReportShelf","stash"]
  end
end
raise "proof mismatch" unless proofs.uniq.one? && !proofs.first.empty?
puts JSON.generate(boot:edge.last["boot"],before:before.size,after:after.size,methods:edge.last["methods"],proofs:proofs.first.size)
