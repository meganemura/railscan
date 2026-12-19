# frozen_string_literal: true
require_relative "write_recovery"

module LiteralEffect
  module_function

  def select_path(events,truth)
    events.flat_map do |event|
      next [event] unless event[:op] == :choice
      arm = truth == event.fetch(:positive) ? 0 : 1
      select_path(event.fetch(:branches).fetch(arm),truth)
    end
  end

  def derive(source,owner,rows,boot)
    facts = WriteRecovery.derive(source,owner,rows,boot,join:true)
    return {} if facts.empty?
    methods = Prism.parse(source).value.statements.body.grep(Prism::ClassNode)
      .select { _1.constant_path.slice == owner }.flat_map { _1.body&.body.to_a }
      .grep(Prism::DefNode).reject(&:receiver).group_by(&:name)
    methods.each_with_object({}) do |(name,defs),out|
      next unless defs.one? && !defs.first.parameters && Prism::StatementsNode === defs.first.body && defs.first.body.body.one?
      call = defs.first.body.body.first
      next unless Prism::CallNode === call && !call.receiver && !call.block && call.arguments&.arguments&.one?
      fact = facts[call.name] or next
      arg = call.arguments.arguments.first
      type = WriteRecovery.literal_type(arg) or next
      edge = TxNormal.match(call,rows,"::#{owner}##{call.name}") or next
      effect = fact[:deps].last
      events = select_path(effect[:events],!%w[nil false].include?(type))
      normal = WriteRecovery.alternatives(events,effect[:field],methods)
      next if normal.include?(nil) || !(normal-fact[:normal]).empty?
      out[name] = {normal:normal.map { _1 == "Result" ? type : _1 }.uniq,
        argument:type,at:arg.location.start_offset,edge:,fact:,path:events.map { _1[:at] },status: :conditional}
    end
  end
end

module LiteralEffect
  # Each literal supplies a demand for an overload, not a closed-world
  # boundary. All values of a selected input type take the same path
  # because every accepted predicate is a bare read of the argument.
  def self.specialize(candidate,proof,sites)
    groups = sites.values.group_by { _1.fetch(:edge).fetch(:target).split("#").last.to_sym }
    groups.each do |name,uses|
      summary = proof[name]
      next unless summary && summary[:parameter] && summary[:normal].size > 1
      next unless uses.all? { _1[:fact] == summary }
      next unless summary.dig(:heap,:status) == :required
      split = {}
      uses.each do |site|
        input = site.fetch(:argument)
        types = site.fetch(:normal)
        next unless types.one?
        raise if split.key?(input) && split[input] != types.first
        split[input] = types.first
      end
      next if split.empty?
      param = summary.fetch(:parameter)
      prefix = "  def #{name}: "
      regexp = /^#{Regexp.escape(prefix)}(.*)$/
      next unless candidate.lines.grep(regexp).one?
      candidate.sub!(regexp) do
        original = Regexp.last_match(1)
        header = "[Result] (Result #{param})"
        raise unless original.start_with?(header)
        suffix = original.delete_prefix(header)
        block = suffix.delete_suffix(" -> ("+summary[:normal].join(" | ")+")")
        raise if block == suffix
        branches = split.map { |input,result| "(#{input} #{param})#{block} -> #{result}" }
        prefix+(branches+[original]).join("\n"+" "*(prefix.size-2)+"| ")
      end
      summary[:split] = split
    end
    candidate
  end
end
