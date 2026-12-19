# frozen_string_literal: true
require "json"
require "rbs"
data = JSON.parse(File.read(ARGV.fetch(0)))
proof = data.fetch("proof")
forward = data.fetch("forward")
owner,_,name = proof.fetch("edge").fetch("key")
body = <<~SIG
  #{forward.fetch("api")}
  class #{owner}
    def self.#{name}: (#{forward.fetch("factory")}) -> #{proof.fetch("post_init")}
  end
  class #{ARGV.fetch(1)}
    #{proof.fetch("field")}: #{proof.fetch("post_init")}
    private def initialize: (#{forward.fetch("constructor")}) -> void
    #{data.fetch("signatures").join("\n  ")}
  end
SIG
RBS::Parser.parse_signature(body)
puts body
