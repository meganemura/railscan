# frozen_string_literal: true
require_relative "bridge133"
require "open3"
require_relative "dispatch133"
require "tmpdir"

module Stage133
  extend self
  # Explicit additional assumptions, not inferred boot facts. Withdraw the entire
  # family where the recorded evidence does not distinguish narrower variants.
  DEPS = {
    "requests"=>%w[rails_params finder guards],
    "exits"=>%w[normal_paths protocol],
    "pick"=>%w[schema nullable_projection],
    "keys"=>%w[schema string_domain],
    "pairs"=>%w[schema pluck],
    "actions"=>%w[schema association save],
    "graphs"=>%w[cache graph_blocks],
    "pages"=>%w[cache relation private_closure],
    "nav"=>%w[normal_paths protocol integer mutation],
    "predicates"=>%w[schema association exists]
  }
  def absorb(data,joined)
    base = JSON.parse(JSON.generate(data[:methods]))
    raise "wrong upstream summary" unless joined.fetch("summary") == data[:summary]
    incoming = joined.fetch("methods")
    raise "inventory mismatch" unless incoming.size == base.size
    counts = Hash.new(0)
    incoming.zip(base,data[:methods]).each do |m,original,record|
      raise "owner mismatch" unless m.except("fields") == original.except("fields")
      raise "arity" unless m.fetch("fields").size == original.fetch("fields").size
      m["fields"].zip(original["fields"],record[:fields]).each do |f,old,target|
        raise "base mismatch" unless f.except("stage","stage_type") == old
        case f.fetch("stage")
        when "conditional"
          t = f.fetch("stage_type")
          raise "invalid incoming" unless m["binding"] == "matched" && !old["typed"] &&
            f["index"] && t.is_a?(String) && !t.empty? && !t.include?("untyped")
          target[:type] = t
          counts[!target[:proposal] ? "other" : (t == target[:proposal] ? "overlap" : "conflict")] += 1
        when "conflict"
          target[:status] = "peer_conflict"
          counts["peer_conflict"] += 1
        end
      end
    end
    counts
  end
  def prepare(data,cut)
    file = "#{__dir__}/catalog133.json"
    raise "catalog" unless Bridge133.sha(file) == "5890f120ebb8610a729d7633e721e681963f82bcbcc1e4a436cef8ace85e1f05"
    catalog = JSON.parse(File.read(file))
    ledger = JSON.parse(File.read("#{__dir__}/lb133.json")).to_h
    five = data.fetch(:methods).to_h { [_1[:key],_1] }
    groups = data[:source].select { _1[:proposal] }.group_by { JSON.parse(_1[:id]).first }.map do |k,refs|
      key = [k[0],k[1]=="singleton",k[2]]
      m = five[key]
      indices = refs.map { _1[:index] }
      origins = indices.map { catalog.fetch(_1.to_s) }.uniq
      raise unless origins.one?
      family,vis = origins.first
      reasons = []
      # Frozen comparison input retained. CACHE_DIR is a Pathname, not an Array.
      reasons << "withdrawn_pathname_join" if indices.include?(977)
      reasons << "missing" unless m
      if m
        reasons << m[:binding] unless m[:binding] == "matched"
        reasons << "visibility" unless m[:visibility] == vis
        reasons << "shape" unless m[:fields].map { _1[:index] }.sort_by(&:to_s) == indices.sort_by(&:to_s)
      end
      slots = refs.map do |r|
        i = r[:index]
        raise unless ledger.fetch(i) == r[:proposal]
        field = m && m[:fields].find { _1[:index] == i }
        reasons << "mapping" unless field && %w[candidate same_spelling different_type_or_spelling].include?(field[:status])
        {index:i,proposed:r[:proposal],prior:field && field[:type]}
      end
      deps = ["dispatch",family,*DEPS.fetch(family)]
      {key:key,matched:reasons.empty?,held:reasons.uniq,slots:slots,dependencies:deps}
    end
    {groups:groups,withdrawn:cut,reserved:[]}
  end
  def run(input)
    Dir.mktmpdir do |dir|
      path = "#{dir}/input.json"
      File.write(path,JSON.generate(input))
      log,ok = Open3.capture2("lean","--run","#{__dir__}/Bridge133.lean",path)
      raise log unless ok.success?
      actual = JSON.parse(log.lines.last)
      expected = input[:groups].flat_map do |g|
        next [] unless g[:matched] && (g[:dependencies] & input[:withdrawn]).empty? &&
          g[:slots].all? { |s| !s[:prior] || s[:prior] == s[:proposed] }
        g[:slots].select { !_1[:prior] }.map { _1[:index] }
      end
      expected -= input.fetch(:reserved)
      raise "Lean disagrees" unless actual == expected
      actual
    end
  end
end

if $PROGRAM_NAME == __FILE__
  derived,root,facts,results,locations,out,*cut = ARGV
  raise "derived root facts results locations-or-dash fresh-dir [withdraw ...]" unless out
  raise unless Bridge133.sha(derived) == "57b1615d67349f151f2db4576fc8905169dc685a933f1a6f8ef72bb9272da134"
  require File.realpath(derived)
  rows = Bridge133.inventory(root)
  data = Bridge133.build(rows,JSON.parse(File.read(facts)),JSON.parse(File.read(results)),
    locations == "-" ? {} : JSON.parse(File.read(locations)))
  original = JSON.generate(data)
  join = ENV["JOIN133"]
  if join
    peer = JSON.parse(File.read(join))
    if ENV.fetch("BRIDGE133")
      raise "bridge checksum" unless Bridge133.sha(ENV.fetch("BRIDGE133")) == peer.fetch("inputs").first
      raise "stage inputs changed" unless JSON.parse(File.read(ENV.fetch("BRIDGE133"))).fetch("digests") ==
        [derived,facts,results,locations].reject { _1 == "-" }.map { Bridge133.sha(_1) }
    end
    incoming = Stage133.absorb(data,peer)
  else
    incoming = {}
  end
  input = Stage133.prepare(data,cut)
  dispatch = ENV["DISPATCH133"]
  manifest = ENV["MANIFEST133"]
  if dispatch || manifest
    d = JSON.parse(File.read(ENV.fetch("DISPATCH133")))
    raise "dispatch facts" unless d.fetch("facts") == Bridge133.sha(facts) &&
      d.fetch("revision") == "75c67854" && d.fetch("verified") == false
    report = Dispatch133.compare(rows,Dispatch133.read_manifest(ENV.fetch("MANIFEST133")),d)
    Dispatch133.attach(input,report)
  end
  ids = Stage133.run(input)
  Dir.mkdir(out)
  File.write("#{out}/dispatch-map.json",JSON.generate(report)) if report
  File.write("#{out}/input.json",JSON.generate(input))
  File.write("#{out}/comparison.json",original)
  summary = {incoming:incoming,summary:data[:summary],bindings:data[:bindings],comparison:data[:comparison],
    conditional:ids,verified:[],withdrawn:cut,
    digests:[derived,facts,results,locations,join,dispatch,manifest].compact.reject { _1=="-" }.map { Bridge133.sha(_1) }}
  File.write("#{out}/summary.json",JSON.generate(summary))
  puts JSON.generate(summary.except(:conditional).merge(conditional_count:ids.size))
end
