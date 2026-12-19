require "sigfactory"
require "fileutils"
require "digest"
class Render < Sigfactory::CLI
  def compare
    project = Sigfactory::Project.open(Dir.pwd)
    declared,facts = declared_facts(project)
    key = @workspace.results_key(facts,project.checked_files)
    base = @workspace.decisions(key) or raise "stale"
    sources = outlines(project,facts)
    rows = JSON.parse(File.read("paths.json"))
    raise unless rows.size == base.methods.size
    withdrawn = ENV["WITHDRAW_FILE"]
    if withdrawn
      rows.each do |r|
        next unless r["candidate"] && r.fetch("dependencies").grep(Hash).any? { _1["file"] == withdrawn }
        r["withdrawn"] = r.delete("candidate")
        r["gap"] = "withdrawn dependency #{withdrawn}"
      end
      raise "no matching dependency" unless rows.any? { _1["withdrawn"] }
    end
    methods = base.methods.zip(rows).map do |m,r|
      raise unless [m.owner,m.name,m.singleton,m.type] == r.values_at("owner","name","singleton","type")
      next m unless (t = r["candidate"])
      raise if m.type || t.include?("untyped")
      r["dependencies"].grep(Hash).each { |e| raise unless Digest::SHA256.file(e.fetch("file")).hexdigest == e.fetch("sha") }
      m.with(type:t,reason:nil,pure:false)
    end
    before,after = [base,base.with(methods:methods)].map do |decisions|
      Sigfactory::Signatures.of(facts,declared,sources,@workspace.contracts,decisions,
        written:written(project,facts),calls:@workspace.module_calls(project.checked_files))
    end
    dir = Dir.mktmpdir("conditional-",Dir.pwd)
    changes = []
    held = []
    eligible = rows.select { _1["candidate"] }.map { _1.values_at("owner","name","singleton") }
    after.each do |path,body|
      next if before.fetch(path) == body
      old = File.read("sig/sigfactory/#{path}")
      raise path unless old == before[path] && old.lines.size == body.lines.size
      owner = nil
      body = old.lines.zip(body.lines).map do |x,y|
        owner = $1 if x =~ /^(?:class|module|interface) ([:\w]+)/
        next x if x == y
        matched = x.match(/^  (?:private )?def (self\.)?`?([\w?!]+=?|==)`?:/)
        next y if matched && eligible.include?([owner,matched[2],!!matched[1]])
        held << [path,x.strip]
        x
      end.join
      next if body == old
      RBS::Parser.parse_signature(body)
      old.lines.zip(body.lines).each do |x,y|
        next if x == y
        raise x unless x.end_with?("-> untyped\n") && y.start_with?(x.delete_suffix("untyped\n")) && !x.include?("forwards_to:")
        changes << [path,x.strip,y.strip]
      end
      FileUtils.mkdir_p(File.dirname("#{dir}/#{path}"))
      File.write("#{dir}/#{path}",body)
    end
    raise changes.inspect unless changes.size == rows.count { _1["candidate"] }
    puts dir
    puts changes.map(&:last)
    count = lambda do |group,include_new|
      derived = group.select { _1["type"] || (include_new && _1["candidate"]) }
      full = derived.count { _1["args"] == [] }
      {returns:derived.size,all:group.size,full:,partial:derived.size-full,unknown:group.size-derived.size,
       parameters:group.sum { Array(_1["args"]).size },missing_args:group.count { !_1["args"] }}
    end
    counts = rows.group_by { _1["owner"] == "::DispatchProbe" ? "added" : "original" }.transform_values { |g| [count.call(g,false),count.call(g,true)] }
    raise unless base.parameters.none?(&:type)
    report = {key:,facts:Digest::SHA256.file(".sigfactory/facts.json").hexdigest,
      assumptions:["standard public Rails and Ruby semantics","stable boot resolution, config, scope and constants",
        "source corresponds to running definitions","no interfering callbacks, conversions, lexical or singleton overrides"],
      known:["1526 6458e9ef argument effects","1526 d5fe48b7 reentry","1523 9dd44dd8 relation scope"],
      accepted:false,held:,counts:,changes:,rows:}
    File.write("#{dir}/report.json",JSON.pretty_generate(report))
    raise unless counts.fetch("original").last[:all] == 81 && counts.fetch("original").last[:missing_args].zero?
    status = rows.select { _1["owner"] == "::DeliveryStatus" }
    raise unless status.size == 4 && status.count { _1["type"] } == 3 && status.none? { _1["candidate"] }
    raise if !withdrawn && counts["added"] && counts["added"].last[:returns] != 6
    puts counts.inspect
  end
end
Dir.chdir(ARGV.fetch(0))
Render.new.compare
