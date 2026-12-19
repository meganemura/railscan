# frozen_string_literal: true

# Crosswalk only. Never substitute facts keys, checker results and lexical
# definition locations for one another. No boot or generated RBS required.
require File.expand_path("verification/derive/inventory")

module PopulationBridge
  module_function
  def key(owner,singleton,name)
    ["::#{owner.delete_prefix('::')}",singleton ? "singleton" : "instance",name.to_s]
  end

  def lexical(root)
    by_path = Inventory.sources(root).group_by { _1[:path] }
    by_path.flat_map do |path,rows|
      ast = Prism.parse_file("#{root}/#{path}")
      raise path unless ast.success?
      nodes = [ast.value]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      special = nodes.grep(Prism::SingletonClassNode)
      rows.map do |r|
        node = r.fetch(:node)
        args = node.parameters&.compact_child_nodes || []
        reason = if node.receiver && !(Prism::SelfNode === node.receiver)
                   "explicit non-self receiver"
                 elsif special.any? { |s| s.location.start_offset < node.location.start_offset && s.location.end_offset >= node.location.end_offset }
                   "singleton class context"
                 elsif r[:key].first.empty?
                   "top level"
                 end
        kinds = {required_parameter_node:"req",optional_parameter_node:"opt",rest_parameter_node:"rest",
                 required_keyword_parameter_node:"keyreq",optional_keyword_parameter_node:"key",
                 keyword_rest_parameter_node:"keyrest",block_parameter_node:"block"}
        {key:key(r[:key].first,!!node.receiver,node.name),path:,sha:r[:sha],def_byte:node.name_loc.start_offset,
         line:node.name_loc.start_line,uncertain:reason,
         params:args.map { |arg| [kinds[arg.type],arg.respond_to?(:name) ? arg.name&.to_s : nil,arg.location.start_offset] }}
      end
    end
  end

  def reconcile(src,facts,results)
    inputs = [src,facts,results || []].map { _1.group_by { |r| r[:key] } }
    inputs.flat_map(&:keys).uniq.sort.map do |k|
      a,b,c = inputs.map { _1.fetch(k,[]) }
      status = if a.size > 1 || b.size > 1
                 :collision
               elsif a.empty? && b.empty?
                 :result_only
               elsif a.empty?
                 :facts_only
               elsif b.empty?
                 :source_only
               elsif a.first[:uncertain]
                 :receiver
               elsif a.first[:params].map { _1.take(2).compact } != b.first[:params] || a.first[:params].any? { !_1.first }
                 :parameter_mismatch
               else
                 :aligned
               end
      {key:k,status:,source:a,facts:b,decisions:results && c,
       decision_state:!results ? :missing_file : c.empty? ? :absent : c.one? ? :present : :collision}
    end
  end

  def summary(rows)
    {source_defs:rows.sum { _1[:source].size },source_slots:rows.sum { _1[:source].sum { |s| 1+s[:params].size } },
     facts_methods:rows.sum { _1[:facts].size },facts_slots:rows.sum { _1[:facts].sum { |f| 1+f[:params].size } },
     common_keys:rows.count { !_1[:source].empty? && !_1[:facts].empty? },
     keys:rows.size,disposition:rows.map { _1[:status] }.tally,decisions:rows.map { _1[:decision_state] }.tally}
  end

  def build(root,results_path)
    path = "#{root}/.sigfactory/facts.json"
    raw = JSON.parse(File.read(path))
    facts = raw.fetch("namespaces").flat_map do |space|
      space.fetch("defined_methods").map do |m|
        name = m.fetch("name")
        singleton = m.fetch("singleton")
        {key:key(space.fetch("name"),singleton,name),params:m.fetch("parameters"),
         gem:space.fetch("gem_methods",[]).include?(singleton ? "self.#{name}" : name),visibility:m["visibility"]}
      end
    end
    loaded = results_path && File.file?(results_path)
    results = if loaded
                JSON.parse(File.read(results_path)).fetch("methods").map do |r|
                  {key:key(r.fetch("owner"),r.fetch("singleton"),r.fetch("name")),type:r["type"],
                   parent_hold:r["reason"].to_s.include?("ActiveJob::Execution#perform")}
                end
              end
    rows = reconcile(lexical(root),facts,results)
    {summary:summary(rows),perform:summary(rows.select { _1[:key].last == "perform" }),rows:,
     facts_sha:Digest::SHA256.file(path).hexdigest,results_sha:loaded ? Digest::SHA256.file(results_path).hexdigest : nil,
     domain:"app/**/*.rb all Prism defs vs namespaces[].defined_methods including gem entries; no inferred identity, no coverage transfer"}
  end
end
if $PROGRAM_NAME == __FILE__
  app,out = ARGV
  info = PopulationBridge.build(app,"#{app}/.sigfactory/results.json")
  File.open(out,"wx") { _1.write(JSON.pretty_generate(info)) }
  p info.slice(:summary,:perform)
end
