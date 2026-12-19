# frozen_string_literal: true
require_relative "write_certificate"
cert = WriteCertificate.pair(ARGV)
raise unless cert[:status] == "conditional" && !cert[:global_field]
ARGV.each do |file|
  tests = [
    ->(a,b,c) { a["boot"] = "0"*64 },
    ->(a,b,c) { a["source"].sub!("percent == 2 ?", "@issue_reason = false; percent == 2 ?") or raise },
    ->(a,b,c) { b["mid"]["calls"].reject! { _1["name"] == "none" } or raise },
    ->(a,b,c) { c["candidate"].sub!("def explain: [Result]", "def explain: [Other]") or raise },
    ->(a,b,c) { c["proof"]["explain"]["deps"].last["effects"]["@issue_reason"]["argument"] = 1 },
    ->(a,b,c) { c["after"]["calls"].find { _1["name"] == "size" && _1["line"] == 185 }["reached"] = [] },
    ->(a,b,c) { c["after"]["diagnostics"].pop }
  ]
  tests.each_with_index do |edit,index|
    sample = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
    edit.call(*sample)
    begin
      WriteCertificate.replay(sample)
    rescue RuntimeError,KeyError
      next
    end
    raise "accepted edit #{index}"
  end
end
