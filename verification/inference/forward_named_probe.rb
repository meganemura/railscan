require "sigfactory"
require "prism"
require "json"
require "digest"
require "tmpdir"
require "fileutils"

# Counterfactual only. Never substitute these rows for original checker output.
module ForwardNamedProbe
  module_function
  NAME = "__probe_forwarded_keywords"
  def rewrite(src)
    return if src.include?(NAME)
    tree = Prism.parse(src)
    return unless tree.success?
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.grep(Prism::CallNode).any? { %i[binding eval local_variables].include?(_1.name) }
    edits = nodes.select { |n| %i[keyword_rest_parameter_node assoc_splat_node].include?(n.type) && n.slice=="**" }
    slots = edits.grep(Prism::KeywordRestParameterNode)
    return unless slots.any? && slots.size*2==edits.size
    return unless nodes.grep(Prism::DefNode).count { |fn|
      next unless slots.include?(fn.parameters&.keyword_rest)
      edits.grep(Prism::AssocSplatNode).one? { |s| s.location.start_offset.between?(fn.location.start_offset,fn.location.end_offset) }
    }==slots.size
    buf = src.b
    edits.map { _1.location.end_offset }.sort.reverse_each { buf.insert(_1,NAME) }
    buf.force_encoding(src.encoding)
    return unless Prism.parse(buf).success? && buf.gsub(NAME,"")==src
    [buf,edits.map { [_1.location.start_line,_1.location.end_column] }]
  end
end

if $PROGRAM_NAME==__FILE__
  run,base,trace,out = ARGV
  log = JSON.parse(File.read(trace))
  raise unless log.fetch("base")==Digest::SHA256.file(base).hexdigest
  paths = log.fetch("failed").keys
  before = JSON.parse(File.read(base)).fetch("files").select { paths.include?(_1["path"]) }
  hashes = JSON.parse(File.read(File.join(run,"sources.json")))
  changes = {}
  Dir.mktmpdir do |dir|
    FileUtils.cp_r(File.join(run,"."),dir)
    paths.each do |p|
      loc = File.join(dir,p)
      raise unless Digest::SHA256.file(loc).hexdigest==hashes[p]
      fresh,edits = ForwardNamedProbe.rewrite(File.read(loc))
      raise unless fresh
      changes[p] = edits
      File.write(loc,fresh)
    end
    project = Sigfactory::Project.new(dir)
    after = project.call_files(paths)
    File.write(out,JSON.generate({changes:,before:,after:,failed:project.failed}))
    p project.failed
    [before,after].each do |rows|
      rows.each { |r| p [r["path"],r["calls"].size,r["diagnostics"].map { _1["code"] }.tally] }
    end
  end
end
