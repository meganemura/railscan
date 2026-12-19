# For each unproven H10 row, reads the name argument of every definition
# site the reason names and asks Recovery.possible whether its fixed ends
# can spell the replaced method's name. A row whose sites all miss keeps
# only the premise interpolation_effects (Recovery.maintain and
# RecoveryEffects.maintainEffects); the rest keep name_coverage.
# The name is read from the source text, not from the running gem, so a
# site the script cannot find or read counts as one that can spell any name.
require "csv"
require "prism"

module H10Names
  module_function

  # Recovery.possible, on bytes.
  def possible(left, right, target)
    left.bytesize + right.bytesize <= target.bytesize &&
      target.byteslice(0, left.bytesize) == left &&
      target.byteslice(target.bytesize - right.bytesize, right.bytesize) == right
  end

  # The fixed ends of a name argument, or nil when nothing is fixed. Several
  # holes join into one middle, which is exact for one hole and keeps every
  # name the real middle parts can give.
  def shape(node)
    case node
    when Prism::SymbolNode, Prism::StringNode then "literal"
    when Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
      first = node.parts.first.is_a?(Prism::StringNode)
      last = node.parts.last.is_a?(Prism::StringNode)
      ascii = node.parts.grep(Prism::StringNode).all? { _1.unescaped.ascii_only? } ? "" : "+nonascii"
      (first && last ? "L+R" : first ? "L" : last ? "R" : "mid") + ascii
    else "dynamic"
    end
  end

  def ends(node)
    case node
    when Prism::SymbolNode, Prism::StringNode then [node.unescaped, ""]
    when Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
      parts = node.parts
      fixed = parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : nil }
      left = fixed.take_while { !_1.nil? }.join
      right = fixed.reverse.take_while { !_1.nil? }.reverse.join
      fixed.none?(&:nil?) ? [left, ""] : [left, right]
    end
  end

  def site_ends(root, file, line, cache)
    path = File.join(root, file)
    return nil unless File.file?(path)
    tree = (cache[path] ||= Prism.parse_file(path).value)
    found = nil
    tree.breadth_first_search do |n|
      found ||= n if n.is_a?(Prism::CallNode) && n.location.start_line == line &&
        %i[define_method alias_method define_singleton_method].include?(n.name)
      false
    end
    arg = found&.arguments&.arguments&.first
    arg && [ends(arg), shape(arg)]
  end

  def sort(rows_path, full_path, sources)
    rows = CSV.read(rows_path, headers: true, col_sep: "\t", quote_char: "\u0000")
    full = CSV.read(full_path, headers: true, col_sep: "\t", quote_char: "\u0000")
    cache = {}
    rows.each_with_index.filter_map do |r, i|
      next unless r["fix"] == "H10" && r["status"] == "unproven"
      text = full[i]["reason_full"].to_s
      target = text[/may replace (?:singleton\()?[^ ]*?[#.]([^ #.]+) at /, 1]
      sites = text.scan(/(?:define_method|alias_method|define_singleton_method) at ([^,\s]+):(\d+)/)
      root = File.join(sources, r["gem"])
      shapes = nil
      verdict =
        if target.nil? || sites.empty? || !File.directory?(root) then "unread"
        else
          found = sites.map { |file, line| site_ends(root, file, line.to_i, cache) }
          shapes = found.map { _1 ? _1[1] : "unread" }
          read = found.map { _1 && _1[0] }
          if read.any?(&:nil?) then "dynamic"
          elsif read.any? { |left, right| possible(left, right, target) } then "can_spell"
          else "all_miss"
          end
        end
      [r["gem"], r["owner"], r["kind"], r["name"], target, sites.size, (shapes || []).uniq.sort.join(","), verdict]
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  out = H10Names.sort(*ARGV)
  puts %w[gem owner kind name target sites shapes verdict].join("\t")
  out.each { puts _1.join("\t") }
  warn out.map(&:last).tally.inspect
end
