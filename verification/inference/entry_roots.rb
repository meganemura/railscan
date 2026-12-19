# frozen_string_literal: true
require_relative "slot_roots"

module EntryRoots
  module_function

  def build(root,dir)
    data = SlotRoots.build(root,dir)
    facts = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))
    jobs = JSON.parse(File.read("#{dir}/report.json")).fetch("evidence").flat_map { _1["deliveries"] || [] }
    groups = facts.fetch("namespaces").group_by { _1["name"] }
    data[:slots].each do |slot|
      next unless slot[:why] == "arg:no observed caller"
      owner,kind,name = slot[:key]
      klass = groups[owner.delete_prefix("::")]
      incoming = jobs.select { _1["owner"] == owner && _1["incoming"]&.any? }
      tasks = jobs.flat_map { _1["tasks"] || [] }.select { _1["job"] == owner.delete_prefix("::") }
      slot[:entry] = if kind == :instance && name == :perform && incoming.one?
        {source:"delivery",sites:incoming.first["incoming"],rule:incoming.first["rule"]}
      elsif kind == :instance && name == :perform && tasks.any?
        {source:"task",tasks:}
      elsif kind == :instance && klass&.one? && (action = klass.first["mailer_actions"]&.find { _1["name"] == name.to_s })
        {source:"mailer",action:}
      elsif kind == :instance && klass&.one? && klass.first["superclass"] == "ActiveModel::Type::Value" &&
          [:cast,:serialize,:deserialize].include?(name)
        {source:"attribute protocol",parent:klass.first["superclass"]}
      else
        {source:"unclassified"}
      end
    end
    data.merge(entry_counts:data[:slots].filter_map { _1.dig(:entry,:source) }.tally,
      caution:"Entry candidates only. No assumption that all callers have been seen.")
  end
end
puts JSON.pretty_generate(EntryRoots.build(*ARGV)) if $PROGRAM_NAME == __FILE__
