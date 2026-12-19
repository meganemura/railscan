require_relative "vote_read"
require "open3"
traces = (0..3).flat_map { |n| %w[key count remove unknown].repeated_permutation(n).to_a }
file = "#{ARGV.first}/edits.json"
File.write(file,JSON.generate(traces))
log,status = Open3.capture2e("lean","--run","#{__dir__}/VoteWrites.lean",file)
raise log unless status.success?
puts log.lines[0...-1]
flags = JSON.parse(log.lines.last)
raise unless flags.size == traces.size
traces.zip(flags).each do |ops,(maybe,unknown)|
  expected = %w[key count].zip(["::String?","::Integer?"]).map do |field,t|
    t if (ops & [field,"unknown"]).empty?
  end
  raise ops.inspect unless maybe == expected && unknown == [nil,expected.last]
  # Two removal patterns, through a retained pair alias and a fresh lookup.
  [[],["x","y",nil],["x","x"]].each do |titles|
    [true,false].each do |hold|
      sample = HistogramConsumer.new(titles)
      ref = sample.rows&.last
      ops.each do |op|
        ref = sample.rows&.last unless hold
        case op
        when "key" then ref[0] = false if ref
        when "count" then ref[1] = "bad" if ref
        when "remove" then sample.rows&.pop
        when "unknown" then sample.rows&.push([false,"bad"])
        end
      end
      raise if maybe.first && !sample.last_title.nil? && !sample.last_title.is_a?(String)
      raise if maybe.last && !sample.last_count.nil? && !sample.last_count.is_a?(Integer)
    end
  end
end
p flags.transpose.map { |profile| profile.transpose.map { |types| types.compact.size } }
File.write("#{ARGV.first}/write_flags.json",JSON.generate(flags))
