# frozen_string_literal: true

# Optional body view. Public void does not describe a direct return
# value. Preserve the old general overload on the ActiveModel API.
module Supers
  def self.apply(target,plan)
    if plan["deps"].any? { _1.start_with?("struct.c/") }
      path = "#{target}/data.rbs"
      from = "class ::Data\n"
      to = from + "  private def initialize: [V] (**V) -> nil\n"
    else
      path = "#{target}/active_model/type/value.rbs"
      from = "  def initialize: (?precision: untyped, ?limit: untyped, ?scale: untyped) ?{ (untyped) -> untyped } -> void"
      to = "  def initialize: () -> nil\n                | " + from.delete_prefix("  def initialize: ")
    end
    s = File.read(path)
    raise path unless s.sub!(from,to)
    RBS::Parser.parse_signature(s)
    File.write(path,"# Research premise for direct calls only\n"+s)
  end
end
