require "json"
require "prism"
require "digest"

# Join previously derived page paths to both checker snapshots.
# Never infer block values from the signature being evaluated.
class PageEntries
  def initialize(root, facts_path, ledger)
    @facts = JSON.parse(File.read(facts_path))
    @root = root
    @proof = JSON.parse(File.read(ledger))
    raise "boot" unless @proof["verified"] == false && @proof["boot"] == Digest::SHA256.file(facts_path).hexdigest
    @rows = @proof.fetch("ledger")
    raise "duplicate owner" unless @rows.map { _1["owner"] }.uniq.size == @rows.size
  end

  def sites(row)
    path,owner,page,wrap = row.values_at("path","owner","name","wrapper")
    row.fetch("hashes").merge(path=>row.fetch("sha")).each do |p,sha|
      raise "source" unless @facts.dig("inputs","files",p) == sha && Digest::SHA256.file("#{@root}/#{p}").hexdigest == sha
    end
    tree = Prism.parse_file("#{@root}/#{path}")
    raise "parse" unless tree.success?
    calls = []
    tree.value.breadth_first_search do |n|
      calls << n if Prism::CallNode === n && [page,wrap].include?(n.name.to_s)
      false
    end
    origins = calls.select { _1.name.to_s == page }
    raise "origin coverage" unless origins.map { [_1.location.start_line,_1.slice] }.sort == row.fetch("origins").map { _1.values_at("line","source") }.sort
    entries = calls.reject { _1.name.to_s == page }.map do |site|
      body = site.block.body.body
      raise "block" unless body.one? && origins.include?(body.first)
      [site.location.start_line,site.arguments.slice,body.first.location.start_line]
    end
    raise "entry coverage" unless entries.any? && entries.sort == row.fetch("entries").sort
    calls.map do |c|
      raise "receiver" if c.receiver || c.safe_navigation?
      [path,c.location.start_line,c.location.start_column,c.name.to_s,"#{owner}##{c.name}"]
    end.sort
  end

  def check(reports, revoked=[])
    names = @rows.flat_map { _1.values_at("name","wrapper") }.uniq
    actual = reports.map do |report|
      report.fetch("files").flat_map do |file|
        next [] unless file["kind"] == "ruby"
        raise "file" unless file["status"] == "typed"
        Array(file["calls"]).filter_map do |call|
          name = call["method_name"]
          next unless names.include?(name)
          owner = call.fetch("self_type")
          raise "unknown dispatch" unless call["kind"] == "typed" && call["receiver_type"] == "self" &&
            call["method_decls"] == ["#{owner}##{name}"] && @rows.any? { _1["owner"] == owner && _1["path"] == file["path"] }
          [file["path"],call.dig("start","line"),call.dig("start","column"),name,call["method_decls"].first]
        end
      end
    end
    raise "snapshots" unless actual.size == 2
    @rows.map do |row|
      owner = row.fetch("owner")
      expected = sites(row)
      matched = actual.all? { |xs| xs.select { _1.first == row["path"] }.sort == expected }
      reasons = []
      reasons << "edge mismatch" unless matched
      reasons << "cache writers" unless row["hit"] && !revoked.include?(owner)
      {owner:,sites:expected,entries:row["entries"],channels:row["channels"],held:reasons,
       conditional:reasons.empty? ? row["tuple"] : nil,verified:false,assumptions:@proof["assumptions"]}
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root,facts,ledger,run,out = ARGV
  bridge = PageEntries.new(root,facts,ledger)
  reports = %w[before after].map { JSON.parse(File.read("#{run}/#{_1}.json")) }
  rows = bridge.check(reports)
  File.write(out,JSON.pretty_generate(rows))
  rows.each { |r| p [r[:owner],r[:sites].size,r[:entries].size,r[:held]] }
end
