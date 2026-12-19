require "active_support"
require "action_view"
require_relative "site_paths"

file = ActionView::StreamingBuffer.instance_method(:capture).source_location.first
src = File.binread(file)
raise unless SitePaths.evidence(src).any? { _1[:route] == [:field,:@block] }
[:normal,:raise].each do |mode|
  outside = []
  stream = ActionView::StreamingBuffer.new(->(value) { outside << value })
  saved = method_ref = exposed = inner = nil
  outer = stream.capture do
    stream.safe_concat("a")
    begin
      inner = stream.capture do
        saved = stream.instance_variable_get(:@block)
        method_ref = stream.method(:safe_concat)
        exposed = method_ref.call("b")
        exposed << "c"
        raise "sentinel" if mode == :raise
      end
    rescue RuntimeError => e
      raise unless mode == :raise && e.message == "sentinel"
    end
    method_ref.call("d")
    raise unless saved.call("e").equal?(exposed)
  end
  method_ref.call("f")
  saved.call("g")
  raise unless outside == ["f"] && outer == "ad" && exposed == "bceg"
  raise unless mode == :raise ? inner.nil? : inner == "bc" && !inner.equal?(exposed)
  puts JSON.generate(sha:Digest::SHA256.hexdigest(src),mode:,outside:,outer:,inner:,exposed:)
end
