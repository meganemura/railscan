# frozen_string_literal: true
require_relative "interval_peer"

rows = File.readlines(ARGV.fetch(1), chomp: true)
raise "incomplete prior inventory" unless rows.size == 1728
raise "width distribution" unless rows.map { _1.split.first }.tally == { "cut" => 1090, "replace" => 319, "0" => 253, "2" => 22, "3" => 22, "4" => 22 }
warn rows.map { _1.split.first }.tally.inspect
cases = {}
rows.each do |row|
  next if %w[cut replace].include?(row)
  width, *ends = row.split
  width = Integer(width)
  raise "missing witness" if ends.empty?
  ends.each do |pair|
    first, n = pair.split(",").map { Integer(_1) }
    raise "invalid size" unless first.positive? && first <= n && n <= 20
    cases[[first,n,width]] = true
    if width.positive?
      cases[[first,n,width-1]] = n == first || n < width
    end
  end
end
puts "import Prior\nopen Mutable.Interval"
cases.each do |(a,n,w),expected|
  e = report(a,n,w)
  puts "example : valid (input #{a} #{n} #{w}) #{e} = true ∧ " \
       "accept (.run (input #{a} #{n} #{w})) #{e} = #{expected} := by decide +kernel"
end
warn "#{cases.size} distinct exit controls"
