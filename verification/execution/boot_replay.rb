require_relative "lower"
require "open3"

# Only normalized, separately attested observations. No application code runs.
def replay(root, observations)
  requests = []
  expected = []
  seen = {}
  observations.each do |row|
    name, column, nn, initial, fresh, assigned = row.values_at("owner","column","not_null","default","new","assigned")
    raise "incomplete" unless %w[default new].all? { |key| row.key?(key) } && [true,false].include?(nn)
    raise "duplicate" if seen[name]
    seen[name] = true
    definitions = []
    Dir.glob("app/models/**/*.rb",base: root).sort.each do |path|
      src = File.binread(File.join(root,path))
      p = Prism.parse(src)
      raise "parse" unless p.success?
      Inventory.walk(p.value) do |d,owner,singleton|
        next unless owner == name && !singleton && d.name == :to_param
        raise "line mismatch" if row.key?("line") && row["line"] != d.location.start_line
        lower = Lower.new(Digest::SHA256.hexdigest(src))
        ir = lower.expr(d.body)
        site = lower.sites.first
        expected_body = lower.ir("seq","",lower.ir("call",site,lower.ir("self")))
        raise "reader shape" unless ir == expected_body && site && site.split(":")[-2] == column
        definitions << {nn: nn,initial: initial,site: site,body: ir}
      end
    end
    raise "definition" unless definitions.size == 1
    requests << definitions.first
    expected << [0, fresh, row["classes"]]
    expected << [1, assigned, row["classes"]] if row.key?("assigned")
  end
  raise "empty" if requests.empty?
  out,ok = Open3.capture2("lean","--run","RecordProbe.lean",stdin_data: requests.map(&:to_json).join("\n")+"\n")
  raise out unless ok.success?
  raise "row count" unless out.lines.size == requests.size
  checks = 0
  out.lines.each do |line|
    states = JSON.parse(line).fetch("states")
    loop do
      i,x,classes = expected.shift
      v = x.nil? ? "null" : {"str"=>{"s"=>x}}
      observed,persisted = states.fetch(i)
      raise "unexpected persistence" unless persisted == false
      if classes
        klass = if observed == "null"
          "NilClass"
        elsif observed.is_a?(Hash) && observed.dig("str","s").is_a?(String)
          "String"
        end
        raise "class mismatch" unless klass && x == klass
      else
        raise "observation mismatch" unless observed == v
      end
      checks += 1
      break unless expected.first&.first == 1
    end
  end
  raise "unconsumed" unless expected.empty?
  checks
end

if $PROGRAM_NAME == __FILE__
  root,file,digest = ARGV
  abort "observation hash mismatch" unless Digest::SHA256.file(file).hexdigest == digest
  puts "#{replay(root,JSON.parse(File.read(file)))} stored observations matched"
end
