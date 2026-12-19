# For the exit_coverage rows whose gem source is at hand, lists the calls
# with no receiver in the def that commonly type as bot (raise, fail, exit,
# abort, throw, loop). Project#partial_result? withholds a result when any
# call in the body types bot, since a bot that is not honest (loop ends on
# StopIteration) can hide the rest of the body. Kernel#raise and fail never
# return, so for them the premise is only that the call reaches Kernel's
# method, which the checker's call record says.
require "csv"
require "prism"

BOT = %i[raise fail exit exit! abort throw loop].freeze
tally = Hash.new(0)
seen = 0
CSV.foreach(ARGV[0], headers: true, col_sep: "\t", quote_char: "\u0000") do |r|
  next unless r["premise"] == "exit_coverage"
  root = File.join(ARGV[1], r["gem"])
  next unless File.directory?(root)
  row = CSV.parse_line(File.foreach(ARGV[2]).find { _1.start_with?("#{r["gem"]}\t#{r["owner"]}\t#{r["kind"]}\t#{r["name"]}\t") }.to_s, col_sep: "\t", quote_char: "\u0000")
  file, line = row && row[4].to_s.split(":")
  path = file && File.join(root, file)
  next unless path && File.file?(path)
  seen += 1
  defn = nil
  Prism.parse_file(path).value.breadth_first_search { |n| defn = n if n.is_a?(Prism::DefNode) && n.location.start_line == line.to_i && n.name.to_s == r["name"] }
  next tally["no_def"] += 1 unless defn
  names = []
  stack = [defn.body].compact
  until stack.empty?
    n = stack.pop
    next if n.is_a?(Prism::DefNode) || n.is_a?(Prism::LambdaNode)
    names << n.name if n.is_a?(Prism::CallNode) && n.receiver.nil? && BOT.include?(n.name)
    stack.concat(n.compact_child_nodes)
  end
  key = names.empty? ? "none" : (names.uniq - %i[raise fail]).empty? ? "raise_only" : "other_bot:#{(names.uniq - %i[raise fail]).sort.join(",")}"
  tally[key] += 1
end
p seen: seen, tally: tally.sort_by { -_2 }.to_h
