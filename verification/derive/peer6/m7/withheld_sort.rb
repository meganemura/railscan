# Sorts withheld gem rows into "contradicted" and "unproven", and names the
# premise each unproven row lacks. It reads the gem sources only to decide
# whether the cache_hits premise of an H12 memo holds inside the gem. It does
# not recover a type: a recovery still needs a product change and a sigtap run.
require "csv"
require "json"

module WithheldSort
  module_function

  MEMO = /\(`@(?<ivar>[A-Za-z_][A-Za-z0-9_]*) \|\|= (?<const>[A-Z][A-Za-z0-9_:]*)\.new[(`]/

  # The premise that Recovery.lean and RecoveryEffects.lean name for each fix.
  def premise(row)
    case row.fetch("fix")
    when "H10" then "name_coverage"
    when "H12" then MEMO.match?(row.fetch("reason")) || row.fetch("reason").include?("||=") ? "cache_hits" : "union_member"
    when "C12b", "C12b/C12" then "hash_values"
    else "branch_coverage"
    end
  end

  # Every place in the gem that can store into the variable, other than the
  # memo itself. A dynamic instance_variable_set or a writer method made by
  # attr_writer/attr_accessor can store anything, so each counts as a write.
  def writers(root, ivar, memo_file, memo_line)
    found = []
    Dir.glob(File.join(root, "**", "*.rb")).each do |path|
      File.foreach(path).with_index(1) do |text, line|
        # The def line names the method; the memo is on it or just below.
        next if path.end_with?(memo_file) && (memo_line..memo_line + 3).cover?(line) && text.include?("@#{ivar} ||= ")
        code = text.sub(/#.*/, "")
        # A nil or false store keeps the invariant: RecoveryEffects.slotInvariant
        # bounds truthy values only, and the next memo read stores Const.new.
        reset = code.match?(/@#{ivar}\b\s*=\s*(?:nil|false)\s*(?:;|$)/)
        # A literal name of another variable cannot reach this one.
        set = code.scan(/instance_variable_set\s*\(?\s*(:"?@?\w+"?|["']@\w+["']|[^,)]+)/).flatten.any? do |arg|
          literal = arg[/\A:?["']?@?(\w+)["']?\z/, 1] if arg.match?(/\A(?::"?@|["']@|:@)/)
          literal.nil? || literal == ivar
        end
        hit = (!reset && code.match?(/@#{ivar}\b\s*(?:\|\||&&|[-+*\/|&]|)=(?!=|~)/)) || set ||
          code.match?(/attr_(?:writer|accessor)\b.*:#{ivar}\b/)
        found << "#{path.delete_prefix(root + "/")}:#{line}" if hit
      end
    end
    found
  end

  def sort(path, sources)
    rows = CSV.read(path, headers: true, col_sep: "\t", quote_char: "\u0000")
    rows.map do |row|
      out = {"gem" => row["gem"], "owner" => row["owner"], "kind" => row["kind"], "name" => row["name"],
             "def" => row["def"], "old_type" => row["old_type"], "fix" => row["fix"]}
      if row["status"] == "contradicted"
        out.merge("state" => "contradicted", "why" => row["evidence"])
      else
        need = premise(row)
        state = {"state" => "unproven", "why" => need}
        memo = MEMO.match(row["reason"])
        root = File.join(sources, row["gem"])
        file, line = row["def"].to_s.split(":")
        if memo && File.directory?(root) && file && line &&
            row["old_type"].delete_prefix("::") == memo[:const].delete_prefix("::")
          others = writers(root, memo[:ivar], file, line.to_i)
          # The only write in the gem is the memo, and Const.new is never
          # false or nil, so the slot holds the constructor's class inside
          # the gem. What can still break it is a writer outside the gem.
          state = others.empty? ? {"state" => "unproven", "why" => "outside_writers"} :
            {"state" => "unproven", "why" => "cache_hits", "writers" => others.first(5)}
        end
        out.merge(state)
      end
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  path, sources = ARGV
  WithheldSort.sort(path, sources).each { |r| puts JSON.generate(r) }
end
