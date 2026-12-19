require "json"
require "digest"

# Translate byte offsets to the ledger's one-based line and byte column.
# An accepted row only identifies a target. The contract still supplies the
# implementation of send, including post-state and exceptional outcomes.
class Dispatch
  def initialize(root, records, events)
    @root = root
    @files = {}
    @events = events
    @by_site = records.group_by do |record|
      path,sha,from,to,name = record.fetch("site")
      [path,sha,from.fetch("line"),from.fetch("column"),to.fetch("line"),to.fetch("column"),name]
    end
  end

  def source(path, sha)
    raise "invalid path" unless path.match?(%r{\Aapp/(models|controllers|helpers|jobs)/[a-zA-Z0-9_/]+\.rb\z})
    @files[[path,sha]] ||= begin
      text = File.binread(File.join(@root,path))
      raise "changed file" unless Digest::SHA256.hexdigest(text) == sha
      offsets = [0]
      text.each_line { |line| offsets << offsets.last + line.bytesize }
      offsets
    end
  end

  def position(lines, byte)
    raise "offset" unless (0..lines.last).cover?(byte)
    line = lines.bsearch_index { |i| i > byte } || lines.size
    [line,byte-lines[line-1]]
  end

  def resolve(definition, site)
    match = /\A(\h{64}):(\d+):(\d+):(.+):(\d+)\z/m.match(site)
    return unless match && Array(definition["sites"]).include?(site) && definition["sha"] == match[1]
    path = definition.fetch("file")
    from,to = match[2].to_i,match[3].to_i
    return unless definition.fetch("start") <= from && from < to && to <= definition.fetch("stop")
    lines = source(path,match[1])
    span = [path, match[1], *position(lines,from), *position(lines,to), match[4]]
    group = @by_site.fetch(span,[])
    return unless group.size == 1
    row = group.first
    return unless row.fetch("hold").empty? && row.fetch("candidates").size == 1
    target = row["candidates"].first
    deps = row.fetch("dependencies")
    return unless target.is_a?(String) && !target.empty? && deps.include?("body:#{target}")
    return unless deps.include?("source:#{path}") && deps.include?("selector:#{match[4]}")
    return unless @events && @events.all? { |e| e.match?(/\A(source|context|lookup|hierarchy|constant|lexical|selector|body|contract):.+/) && !deps.include?(e) }
    {key: site, target: target, dependencies: deps, complete: row["complete"] == true}
  end
end
