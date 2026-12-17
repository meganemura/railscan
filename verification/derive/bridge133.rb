# frozen_string_literal: true
require_relative "inventory"

module Bridge133
  extend self
  KINDS = {required_parameter_node:"req",optional_parameter_node:"opt",rest_parameter_node:"rest",
    optional_keyword_parameter_node:"key",required_keyword_parameter_node:"keyreq",block_parameter_node:"block"}
  def sha(file) = Digest::SHA256.file(file).hexdigest
  def inventory(root)
    file = "#{__dir__}/lb133.json"
    raise "ledger" unless sha(file) == "23c0dd15081ae0463f8990056ecc09a174cd3556d841084d9ca37c1316512351"
    ledger = JSON.parse(File.read(file)).to_h
    rows = Inventory.sources(root)
    ids = []
    rows.each do |r|
      r[:key] = r[:key].map(&:to_s)
      r[:signature] = (r[:node].parameters&.compact_child_nodes || []).map { |n| [KINDS.fetch(n.type),n.name&.to_s] }
      r[:slots] = (0..r[:signature].length).map do |i|
        index = ids.size
        id = JSON.generate([*r.values_at(:key,:path,:sha,:site),i])
        ids << id
        {index:index,id:id,proposal:ledger[index],param:r[:signature][i]}
      end
    end
    raise "source inventory changed" unless Digest::SHA256.hexdigest(JSON.generate(ids)) ==
      "86e4e269e625a2be414aeb7c174010b28d4d09b374df26eafcd2abdeadc49e42"
    rows
  end

  def raw_key(m) = m.fetch_values("owner","singleton","name")
  def build(rows,facts,results,locations)
    slots = Derived.slots(facts,results)
    own = rows.group_by { |r| [r[:key][0],r[:key][1]=="singleton",r[:key][2]] }
    runtime = facts.fetch("namespaces").flat_map { |n|
      n.fetch("defined_methods").map { |m| m.merge("owner"=>"::#{n.fetch("name")}") }
    }.group_by { raw_key(_1) }
    returns = results.fetch("methods").group_by { raw_key(_1) }
    params = results.fetch("parameters").group_by { _1.fetch_values("owner","method","parameter") }
    mapped = {}
    detail = slots.map do |key,s|
      owner,single,name = key
      definitions = own.fetch(key,[])
      r = definitions.first if definitions.one?
      method = runtime.fetch(key).first
      at = locations[JSON.generate(key)]
      binding = if !r then definitions.empty? ? "no_static_def" : "multiple_defs"
      elsif !runtime[key].one? then "duplicate_fact"
      elsif at.nil? then "location_missing"
      elsif at != [r[:path],r[:site].first,r[:sha]] then "location_changed"
      else "matched"
      end
      collisions = slots.key?([owner,!single,name])
      fields = [[nil,s.fetch("result")],*s.fetch("params").to_a].map do |param,typed|
        given = param ? params.fetch([owner,name,param],[]) : returns.fetch(key,[])
        type = given.last&.fetch("type",nil)
        refs = r ? r[:slots].select { |t| param ? t[:param]&.last == param : t[:param].nil? } : []
        ref = refs.first if refs.one?
        status = if !ref then "unmapped"
        elsif param && (collisions || method.fetch("parameters").count { _1.last == param } != 1 ||
          !method.fetch("parameters").include?(ref[:param])) then "ambiguous_param"
        elsif given.size > 1 then "duplicate_decision"
        elsif !ref[:proposal] then "outside_slice"
        elsif !typed then "candidate"
        elsif type == ref[:proposal] then "same_spelling"
        else "different_type_or_spelling"
        end
        mapped[ref[:index]] = [key,param,status,binding] if ref
        {param:param,typed:typed,type:type,index:ref&.fetch(:index),proposal:ref&.fetch(:proposal),status:status}
      end
      {key:key,binding:binding,location:at,visibility:method["visibility"],fields:fields}
    end
    all = rows.flat_map { |r| r[:slots].map { |s| s.merge(match:mapped[s[:index]],
      exclusion:(s[:param]&.first=="block" ? "block" : "no_unique_mapping")) } }
    all.each { |s| s.delete(:exclusion) if s[:match] }
    summary = Derived.summary(slots)
    fields = detail.flat_map { _1[:fields] }
    raise unless fields.size == summary["slots"] && fields.count { _1[:typed] } == summary["derived"]
    {summary:summary,bindings:detail.map { _1[:binding] }.tally,comparison:fields.map { _1[:status] }.tally,
      static:all.size,proposed:all.count { _1[:proposal] },
      unmatched:all.reject { _1[:match] }.map { _1[:exclusion] }.tally,
      unmatched_proposed:all.count { _1[:proposal] && !_1[:match] },methods:detail,source:all}
  end
end

if $PROGRAM_NAME == __FILE__
  derived,root,facts,results,out,locations = ARGV
  raise "derived.rb root facts results new-report [locations]" unless out
  raise "wrong derived.rb" unless Bridge133.sha(derived) == "57b1615d67349f151f2db4576fc8905169dc685a933f1a6f8ef72bb9272da134"
  require File.realpath(derived)
  rows = Bridge133.inventory(root)
  data = Bridge133.build(rows,JSON.parse(File.read(facts)),JSON.parse(File.read(results)),
    locations ? JSON.parse(File.read(locations)) : {})
  data[:digests] = [derived,facts,results,locations].compact.map { Bridge133.sha(_1) }
  data[:conditional_only] = true
  File.open(out,"wx") { _1.puts JSON.generate(data) }
  puts JSON.generate(data.except(:methods,:source))
end
