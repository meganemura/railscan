# frozen_string_literal: true

require "digest"
require "steep"
peer = File.expand_path(ARGV.fetch(0))
raise "wrong peer" unless Digest::SHA256.file(peer).hexdigest == "1c4042f82cbd2d716c4b6164093e02ec870b830f882b27cf716ce24ebb315cc0"
require peer

def snapshot(buffer)
  ranges = buffer.instance_variable_get(:@ranges).map { |lo, hi| "(#{lo},#{hi})" }
  "⟨#{buffer.floor},[#{ranges.join(',')}],#{buffer.exact?},#{buffer.instance_variable_get(:@unknown)}⟩"
end

def report(initial, n, width)
  literal = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("prior.rb", 1,
    source: "[" + Array.new(initial, "ParcelTicket.new").join(",") + "]"))
  b = Sigfactory::ReceiverPaths::YieldBuffer.new(literal, ["ParcelTicket"])
  (n - initial).times { b.write(true, true) }
  pre = snapshot(b)
  b.splice(0, width, 1, [false])
  "⟨#{pre},#{snapshot(b)}⟩"
end
