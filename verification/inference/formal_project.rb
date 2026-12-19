# frozen_string_literal: true

require "tmpdir"
require_relative "source_snapshot"
require File.expand_path("verification/targets/combined_parameters")

# The fixtures have a closed caller set per class, and contain
# exactly one definition of each method. Never use the regenerated
# header alone as proof of the caller set.
class FormalProject < Sigfactory::ScarpProject
  def initialize(root, slots, snapshot, consumers: [:display_item])
    super(root)
    @consumers = consumers
    @slots = slots
    @snapshot = snapshot
  end

  def calls(paths = [])
    verify_sources
    rows = super
    verify_sources
    rows
  end

  private

  def verify_sources
    names = checked_files.grep(/\.rb\z/)
    raise "source mismatch" unless @snapshot.matches?(names)
    @owners = Hash.new(0)
    names.each do |path|
      source = File.read(File.join(@root, path))
      root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new(path, 1, source: source))
      next unless root
      entries = root.type == :begin ? root.children : [root]
      entries.each do |entry|
        raise "unknown top level" unless entry.type == :class
        name, parent, body = entry.children
        raise "unknown class" unless name.type == :const && !name.children.first && !parent
        if %i[BasicObject Object Numeric Integer String].include?(name.children.last)
          raise "library contract may be replaced"
        end
        @owners[name.children.last] += 1
        next unless body
        members = body.type == :begin ? body.children : [body]
        members.each do |member|
          next if member.type == :def
          next if member.type == :send && member.children == [nil, :private]
          raise "unknown class effect"
        end
      end
    end
  end

  def receiver_paths(file, parents)
    flow = super
    known = flow.instance_variable_get(:@known)
    Sigfactory::ReceiverPaths.new(parents, lambda do |part|
      known.call(part) || (part.type == :lvar && proven?(part, parents))
    end)
  end

  def proven?(part, parents)
    cursor = part
    while (parent = parents[cursor])
      if parent.type == :def
        name, args, body = parent.children
        return false unless args.children.all? { _1.type == :arg }
        return false unless args.children.any? { _1.children.first == part.children.first }
        owner = parents[parent]
        owner = parents[owner] if owner&.type == :begin
        return false unless owner&.type == :class
        outer = parents[owner]
        return false if outer && (outer.type != :begin || parents[outer])
        constant, superclass, members = owner.children
        return false unless constant.type == :const && !constant.children.first && !superclass
        return false unless @owners && @owners[constant.children.last] == 1
        entries = members.type == :begin ? members.children : [members]
        return false unless entries.count { _1.type == :def && _1.children.first == name } == 1
        key = ["::#{constant.children.last}", name.to_s, part.children.first.to_s]
        return pure?(body) && @slots.include?(key)
      end
      cursor = parent
    end
    false
  end

  def pure?(node)
    return true unless node.is_a?(Parser::AST::Node)
    if node.type == :send
      receiver, name, *args = node.children
      return false unless (receiver.nil? && @consumers.include?(name) && args.one?) ||
                          (receiver && %i[size abs].include?(name) && args.empty?)
    elsif !%i[begin if lvar str int].include?(node.type)
      return false
    end
    node.children.all? { pure?(_1) }
  end
end
