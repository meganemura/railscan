# frozen_string_literal: true
require "digest"

# Save the actual premise text. These are assumptions, not facts proved
# by a successful type check. Reject visible contradictions locally.
module GatewayAxioms
  module_function

  def index(contracts)
    contracts.each_with_object({}) do |contract,entries|
      contract.typed.each do |member|
        key = ["::#{member.owner}",member.name.to_sym]
        (entries[key] ||= []) << {contract:contract.name,assumed:contract.assumed,
          type:member.type,premises:contract.premises.map(&:to_h)}
      end
    end
  end

  def compatible?(owner,selector,arguments)
    return true unless owner == "::ActionController::Instrumentation" && selector == :render
    arguments.each do |arg|
      next unless %i[hash kwargs].include?(arg.type)
      arg.children.each do |pair|
        return false unless pair.type == :pair
        key,value = pair.children
        return false unless %i[sym str].include?(key.type)
        case key.children.first.to_s
        when "stream"
          return false unless %i[false nil].include?(value.type)
        when "plain","html","body"
          return false if %i[nil true false int float sym array hash regexp].include?(value.type)
        end
      end
    end
    true
  end
end
