require_relative "tag_buffer_probe"
require "rbs"
probe = ARGV.fetch(3)
samples = File.read("#{probe}/control.json")
raise unless Digest::SHA256.hexdigest(samples) == "095182a21a90cd87dfa7c47436a6405bfe6e6e374964da0e9dba4750140ef554"
raise unless Digest::SHA256.file("#{probe}/body.json").hexdigest == "2d35464bff11ba220f1f05ead24154c4ee734fa84001f5c2b5e69eb74471a843"
class ProbeCalls < BufferHost
  attr_writer :flag
  def once(&block) = pass(&block)
  def pass = yield
end
bodies = JSON.parse(samples).map(&:first) + ["once { opaque }","if @flag; 'ok'; else; break 42; end","if @flag; 'ok'; else; raise; end"]
bodies.each_with_index do |body,i|
  ProbeCalls.class_eval("def probe_#{i}; house_toolbar_button('bold') { #{body} }; end")
end
def decode(raw)
  decls = RBS::Parser.parse_signature(raw).last
  raise unless decls.one? && decls.first.name.to_s == "::ProbeCalls"
  decls.first.members.map do |m|
    raise unless m.kind == :instance && m.overloads.one?
    mt = m.overloads.first.method_type
    raise unless mt.to_s.start_with?("() -> ")
    ty = mt.type.return_type
    labels = RBS::Types::Union === ty ? ty.types : [ty]
    [m.name.to_s,labels.map(&:to_s).sort]
  end
end
host = ProbeCalls.new
observed = bodies.each_index.filter_map do |i|
  next if i == 12
  name = "probe_#{i}"
  types = [true,false].filter_map do |flag|
    host.flag = flag
    begin
      v = host.public_send(name)
      raise TypeError unless v == 42 || v.is_a?(ActiveSupport::SafeBuffer)
      "::#{v.class}"
    rescue RuntimeError => ex
      raise unless [8,9,14].include?(i) && ex.message.empty?
      nil
    end
  end
  [name,types.uniq.sort] unless types.empty?
end
raw = File.read("#{probe}/probe.rbs")
raise unless observed.size == 12 && decode(raw) == observed
raise if decode(raw.sub(" | ::Integer","")) == observed
raise if decode(raw.sub("::Integer","::ActiveSupport::SafeBuffer")) == observed
p observed.map(&:last).tally
