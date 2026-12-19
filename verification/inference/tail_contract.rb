# frozen_string_literal: true
require_relative "exit_slice"
require_relative "format_proof"

# Independent normal-exit slice. The two dispatch sets are supplied premises.
module TailContract
  module_function

  def check(builder, fn, owners, receivers)
    sites, tail = ExitSlice.exits(fn.body)
    return unless Prism::CallNode === tail && !tail.block
    get = tail.receiver
    return unless Prism::CallNode === get && !get.receiver && !get.arguments && !get.block
    return if owners.empty? || receivers.empty?
    first = owners.uniq.map { FormatProof.read(builder,_1,get.name) }
    expected = first.flatten.map { _1[:result] }.uniq
    return unless expected.one?
    nullable = expected.first.end_with?("?")
    return if nullable && !tail.safe_navigation?
    base = expected.first.delete_suffix("?")
    return unless receivers.include?(base)
    last = receivers.uniq.map { FormatProof.read(builder,_1,tail.name) }
    return if (first + last).any?(&:empty?)
    results = last.flatten.map { _1[:result] }.uniq
    return unless results.one?
    result = [results.first.delete_suffix("?")]
    return unless [base,*result].all? { /\A(?:::[A-Z]\w*)+\z/.match?(_1) }
    nil_paths = []
    nil_paths << :skipped if nullable
    nil_paths << :returned if results.first.end_with?("?")
    result << "nil" unless nil_paths.empty?
    {status: :conditional, nil_paths:,
     normal:(sites.map(&:last)+result).uniq, exits:sites.sort,
     line:tail.location.start_line, method_digest:Digest::SHA256.hexdigest(fn.slice),
     getter:first, send:last, assumptions:[
       "complete runtime dispatch on both calls, including subclass overrides",
       "every normal argument tuple covered by the API domain, including container and batch forms",
       "same source, boot and API definitions, no replacement during argument evaluation",
       "ordinary returns or exceptions only, no nonlocal block exits"
     ]}
  rescue StandardError => e
    {status: :unread, reason:e.class.name}
  end
end
