require "json"
require "digest"
require "prism"

# These are hypotheses about public contracts, never proof of an active Ruby body.
module DispatchLedger
  CONTRACTS = {
    "::Time.current" => "(::Time | ::ActiveSupport::TimeWithZone)",
    "::ActiveRecord::Persistence#new_record?" => "bool",
    "::ActiveRecord::Persistence#persisted?" => "bool",
    "::ActiveRecord::Persistence#destroyed?" => "bool",
    "::ActionController::Parameters#permitted?" => "bool"
  }.freeze
  module_function
  def classify(c)
    return "receiver:#{c.dig("receiver","node") || "other"}" if c["kind"]=="untyped"
    return c["kind"] || "unclassified" unless c["kind"]=="typed"
    return "missing declaration" if Array(c["method_decls"]).empty?
    return "multiple declarations" if c["method_decls"].size>1
    return "missing return" if c["return_type"]=="untyped"
    return "partial return" if c["return_type"].to_s.include?("untyped")
    "typed declaration"
  end

  def row(path,sha,c,b,refinement)
    name=c["method_name"]
    recv=c["receiver_type"]=="self" ? c["self_type"] : c["receiver_type"]
    targets=Array(c["method_decls"]).uniq.sort
    same=b && b.values_at("kind","method_decls","receiver_type","self_type")==c.values_at("kind","method_decls","receiver_type","self_type")
    hold=[]
    hold << "lexical refinement" if refinement
    hold << "receiver or candidates changed" unless same
    hold << "non-unique or untyped" unless c["kind"]=="typed" && targets.one?
    hold << "receiver open" if !recv || recv=="untyped" || recv.include?("|")
    hold << "special call" unless %w[send block].include?(c["node"])
    keys=["source:#{path}","context:#{path}:#{c.dig("start","line")}","lookup:#{recv}:#{name}",
      "hierarchy:#{recv}","constant:#{recv}","lexical:#{path}","selector:#{name}"]
    targets.each { |t| keys << "body:#{t}" }
    proposed=nil
    if hold.empty? && c["return_type"]=="untyped" && CONTRACTS.key?(targets.first)
      proposed=CONTRACTS.fetch(targets.first)
      keys << "contract:#{targets.first}"
    end
    {site:[path,sha,c["start"],c["end"],name],receiver:recv,context:c["self_type"],node:c["node"],
     candidates:targets,original:c["return_type"],classification:classify(c),hold:,conditional:proposed,
     dependencies:keys,complete:false,rename:false}
  end

  def dirty?(row,events)
    return true if !events || (events & %w[unknown reload boot]).any?
    events.any? { |event| !event.match?(/\A(?:source|context|lookup|hierarchy|constant|lexical|selector|body|contract):.+/) || row[:dependencies].include?(event) }
  end

  def run(root,saved,run,methods,out)
    boot="#{saved}/full/facts.json"
    f=JSON.parse(File.read(boot))
    ledger=JSON.parse(File.read(methods))
    raise "boot" unless ledger.fetch("boot")==Digest::SHA256.file(boot).hexdigest
    sig="#{run}/sig/sigfactory"
    raise "RBS" unless ledger.fetch("signatures")==Dir.glob("**/*.rbs",base:sig).to_h { [_1,Digest::SHA256.file("#{sig}/#{_1}").hexdigest] }
    paths=Dir.glob("app/**/*.rb",base:root).sort
    missing=[]
    if File.file?("#{run}/sources.json")
      inputs=f.dig("inputs","files").select { |path,_| path.end_with?(".rb") }
      missing=inputs.keys.reject { |p| File.file?("#{root}/#{p}") }
      raise "missing inputs" unless (missing-["config/sigfactory.rb"]).empty?
      inputs=inputs.except(*missing)
      raise "manifest" unless JSON.parse(File.read("#{run}/sources.json")) == inputs
      paths=inputs.keys.sort
    end
    before,after=%w[before after].map do |label|
      files=JSON.parse(File.read("#{run}/#{label}.json")).fetch("files").select { _1["kind"]=="ruby" }
      raise "file coverage" unless files.map { _1["path"] }.sort==paths && files.all? { _1["status"]=="typed" }
      files.to_h { [_1["path"],_1.fetch("calls")] }
    end
    rows=paths.flat_map do |path|
      sha=Digest::SHA256.file("#{root}/#{path}").hexdigest
      raise path unless sha==f.dig("inputs","files",path) && sha==Digest::SHA256.file("#{run}/#{path}").hexdigest
      tree=Prism.parse_file("#{root}/#{path}")
      raise path unless tree.success?
      ref=!!tree.value.breadth_first_search { |n| Prism::CallNode===n && %i[using refine].include?(n.name) }
      index=before.fetch(path).group_by { _1.values_at("start","end","method_name") }
      after.fetch(path).map do |c|
        group=index[c.values_at("start","end","method_name")]
        row(path,sha,c,group&.one? ? group.first : nil,ref)
      end
    end
    groups=rows.group_by { _1[:site] }
    groups.each_value do |group|
      next if group.one?
      group.each_with_index do |row,i|
        row[:ordinal]=i
        row[:hold] << "ambiguous source span"
        row[:conditional]=nil
      end
    end
    methods=ledger.fetch("methods")
    methods.each do |m|
      m["missing_args"]=m["params"].select { |_,known| !known }.keys
      m["cause"]=if m["result"]
        m["missing_args"].empty? ? "full" : "arguments"
      else
        case m["reason"]
        when /read no def/ then "definition missing"
        when /attribute rea/ then "reader"
        when /it overrides/ then "override"
        when /because the receiver/ then "receiver"
        when /because the result/ then "callee"
        when /because .*parameter/ then "parameter"
        when nil then "no decision"
        else "other return"
        end
      end
    end
    stats={missing:,distinct_keys:groups.size,ambiguous_keys:groups.values.count { _1.size>1 },files:paths.size,calls:rows.size,causes:rows.map { _1[:classification] }.tally,
      untyped:rows.count { _1[:original]=="untyped" },conditional:rows.filter_map { _1[:conditional] && _1[:candidates].first }.tally,
      definitions:methods.size,method_causes:methods.map { _1["cause"] }.tally,unknown_params:methods.sum { _1["missing_args"].size }}
    File.write(out,JSON.generate({boot:ledger["boot"],stats:,rows:,methods:,verified:false,
      assumptions:["checker declarations are candidates only","conditional requires exact receiver coverage and standard active contracts on every normal path, stable lookup, no hidden overrides",
      "emit all affected receiver/selector keys for inheritance, prepend, singleton, alias, visibility, generation and dynamic changes; otherwise emit unknown","rebuild census on new sites"]}))
    p stats
  end
end
DispatchLedger.run(*ARGV) if $PROGRAM_NAME==__FILE__
