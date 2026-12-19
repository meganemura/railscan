# frozen_string_literal: true

require_relative "live_members"

# Diagnostics only. A pair is not a closed set of possible receivers.
module AncestorPairs
  # Follow actual super links. Stop on any missing or ambiguous witness.
  def self.path(child, parent, group)
    cursor = child.method
    seen = []
    while cursor && seen.size < group.size
      code = RubyVM::InstructionSequence.of(cursor)
      matches = group.select do |entry, _|
        entry.root.equal?(cursor.owner) && entry.code.equal?(code) &&
          cursor.original_name == entry.name && cursor.name == entry.name
      end
      return unless matches.one?
      entry, row = matches.first
      key = row.fetch("key")
      return if seen.include?(key)
      seen << key
      return seen if entry.equal?(parent)
      cursor = cursor.super_method
    end
    nil
  end

  def self.run(payload, expected)
    live = LiveMembers.verified(payload, expected)
    candidates = JSON.parse(payload).zip(live.fetch(:results)).filter_map do |row, result|
      next unless result.fetch(:candidate) && result.fetch(:status) == :public_match
      root = LoadedExitAudit.loaded(row.fetch("key").split("#").first)
      entry = LoadedExits.capture(root, row.fetch("name").to_sym) if root
      raise "stale root" unless entry && LiveMembers.compare(root, row, entry) == :public_match
      [entry, row]
    end
    pairs = []
    candidates.group_by { |entry, _| entry.name }.each_value do |group|
      group.permutation(2) do |(child, x), (parent, y)|
        chain = Module.instance_method(:ancestors).bind_call(child.root)
        i, j = [child, parent].map { |entry| chain.index { _1.equal?(entry.root) } }
        next unless i && j && i < j
        target = child.method.super_method
        immediate = !!(target && target.owner.equal?(parent.root) &&
                       RubyVM::InstructionSequence.of(target).equal?(parent.code))
        pairs << { child: x.fetch("key"), parent: y.fetch("key"), immediate:, path: path(child, parent, group),
                   same: x.fetch("member") == y.fetch("member") }
      end
    end
    candidates.each do |entry, row|
      root = LoadedExitAudit.loaded(row.fetch("key").split("#").first)
      raise "changed during comparison" unless root.equal?(entry.root) && LoadedExits.current?(entry)
    end
    pairs
  end
end
