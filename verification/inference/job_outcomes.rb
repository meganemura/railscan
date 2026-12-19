# frozen_string_literal: true
# ④ e63cc257's control flow, with occurrence-specific checker values.
require File.expand_path(ENV.fetch("EXIT_RULES","verification/dispatch/actions/exits.rb"))
class JobOutcomes < Exits
  def initialize(row,positions)
    super(off:API.keys+BACK)
    @row,@positions = row,positions
  end

  def visit(node)
    return super unless Prism::CallNode === node
    return super if !node.receiver && [:raise,:fail].include?(node.name)
    inspect_nested(node)
    loc = node.location
    matches = @positions.select do |(path,a,b,name),kind,_|
      @row[:path] == path && kind == "typed" && node.name.to_s == name &&
        a.values_at("line","column") == [loc.start_line,loc.start_character_column] &&
        b.values_at("line","column") == [loc.end_line,loc.end_character_column]
    end
    return value(node,nil) unless matches.one?
    type = matches.first.last.to_s
    return value(node,nil) unless type.match?(/\A(?:::String|::Integer|::Array\[::[\w:]+\]|true|false|nil|bool)\z/)
    types = type == "bool" ? %w[true false] : [type]
    types.flat_map { |t| value(node,t,["checker/#{@row[:path]}/#{loc.start_offset}/#{loc.end_offset}/#{t}"]) }
  end
end
