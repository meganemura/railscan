require_relative "witness"
require "rbs"
require "open3"

# Input is a selected set of producer rows, never all installed methods.
# Report source syntax separately from explicit producer trace events.
module GemSites
  def self.check(root,rows)
    raise "empty input" if rows.empty?
    root = File.realpath(root)
    lemmas,sites,events,files = {},{},{},{}
    pairs,indices,syntax = [],[],[]
    report = rows.map.with_index do |row,i|
      id,file,sha,line,owner,side,name,type = row.fetch_values("lemma","file","sha256","line","owner","singleton","name","type")
      raise "identity" unless [id,file,owner,name,type].all? { |s| String === s && !s.empty? } &&
        [true,false].include?(side) && Integer === line && line.positive?
      raise "duplicate lemma" if lemmas.key?(id)
      lemmas[id] = true
      path = File.realpath(File.join(root,file))
      raise "outside root" unless path.start_with?(root+"/")
      data,digest,defs = files[path] ||= begin
        bytes = File.binread(path)
        parsed = Prism.parse(bytes)
        raise "parse" unless parsed.success?
        found = []
        Inventory.walk(parsed.value) { |d,o,s| found << [d,o,s] }
        [bytes,Digest::SHA256.hexdigest(bytes),found]
      end
      raise "stale source" unless sha == digest
      candidates = defs.select do |d,o,s|
        d.location.start_line == line && o == owner.delete_prefix("::") &&
          !o.empty? && !o.include?("?") && s == side && d.name.to_s == name
      end
      raise "ambiguous or missing definition" unless candidates.one?
      d = candidates.first.first
      loc = d.location
      raise "slice" unless data.byteslice(loc.start_offset...loc.end_offset) == d.slice.b
      key = [path,loc.start_offset,loc.end_offset]
      raise "duplicate site" if sites.key?(key)
      sites[key] = id
      parsed_type = RBS::Parser.parse_type(type,require_eof:true)
      raise "untyped" if parsed_type.is_a?(RBS::Types::Bases::Any)
      row.fetch("applications",[]).each do |app|
        event,rule = app.fetch_values("event","rule")
        raise "invalid event" unless [event,rule].all? { |s| String === s && !s.empty? }
        raise "duplicate event" if events.key?(event)
        events[event] = rule
      end
      kinds = []
      Inventory.nodes(d.body) { |node| kinds << node.type.to_s }
      syntax.concat(kinds.uniq)
      item = {lemma:id,span:key.drop(1),result:parsed_type.to_s,lowered:false,witness:false}
      begin
        ir = Lower.new(sha).expr(d.body)
        item[:lowered] = true
        src = Witness.new(d.slice,sha,loc.start_offset).body(name)
        pairs << {src:,ir:}
        indices << i
      rescue Lower::Unsupported, Witness::Unsupported => e
        item[:gap] = e.class.name
      end
      item
    end
    unless pairs.empty?
      data = pairs.map { |p| JSON.generate(p)+"\n" }.join
      out,status = Open3.capture2("lean","--run","CheckTranslation.lean",stdin_data:data)
      raise out unless status.success?
      checks = out.lines.map(&:chomp)
      raise "invalid checker response" unless checks.size == pairs.size && (checks-%w[true false]).empty?
      indices.zip(checks).each do |idx,accepted|
        report[idx][:witness] = accepted == "true"
        report[idx][:gap] = "tree mismatch" if accepted == "false"
      end
    end
    rank = ->(items) { items.tally.sort_by { |k,n| [-n,k] }.to_h }
    {definitions:report,syntax_by_definition:rank.call(syntax),
     traced_definitions:rows.count { |r| !r.fetch("applications",[]).empty? },
     application_counts:events.empty? ? nil : rank.call(events.values)}
  end
end
if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(GemSites.check(ARGV.fetch(0),File.readlines(ARGV.fetch(1)).map { |l| JSON.parse(l) }))
end
