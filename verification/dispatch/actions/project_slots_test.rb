require_relative "project_slots"
require "tmpdir"

derived, saved, ledger = ARGV
result = ProjectSlots.run(derived,saved,ledger)
counts = result[:rows].select { _1[:status] == "gain" }
raise unless result[:projected]["derived"] - result[:base]["derived"] == counts.size
raise unless result[:projected]["slots"] == result[:base]["slots"]
Dir.mktmpdir do |dir|
  file = "#{dir}/ledger.json"
  {
    /boot/ => ->(a) { a["boot"] = "wrong" },
    /source/ => ->(a) { a["records"].first["key"][1] = "wrong" },
    /ambiguous/ => ->(a) { a["records"] << a["records"].first },
    /parameters/ => ->(a) { a["records"].find { _1["slots"].size > 1 }["slots"][1]["parameter"] = "fake" },
    /decision drift/ => ->(a) { a["records"].first["slots"].first["original"] = "::Other" },
    /slot index/ => ->(a) { a["records"].first["slots"].first["slot"] = 5 }
  }.each do |pattern, edit|
    data = JSON.parse(File.read(ledger))
    edit.call(data)
    File.write(file,JSON.generate(data))
    begin
      ProjectSlots.run(derived,saved,file)
    rescue StandardError => e
      raise unless pattern.match?(e.message)
      next
    end
    raise "missed #{pattern}"
  end
end
puts "gain #{counts.size}, six mismatches rejected"
