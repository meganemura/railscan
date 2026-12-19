# If a receiver evaluation produces nil, a contiguous chain of safe
# sends returns nil without evaluating the arguments at those sites.
# Stop on ordinary sends. This does not claim the first receiver is nil.
require "prism"
require "json"
require "digest"

module Navigation
  def self.scan(source)
    parsed = Prism.parse(source)
    return unless parsed.success?
    queue = [parsed.value]
    spans = {}
    queue.each do |n|
      queue.concat(n.compact_child_nodes)
      next unless Prism::CallNode === n && n.safe_navigation?
      node = n
      chain = []
      while Prism::CallNode === node && node.safe_navigation?
        chain << node.call_operator_loc.start_offset
        node = node.receiver
      end
      spans[n.call_operator_loc.start_offset] = {
        receiver: [node.location.start_offset, node.location.end_offset],
        direct_nil: Prism::NilNode === node, operators: chain.reverse
      }
    end
    spans.values
  end
end

if $PROGRAM_NAME == __FILE__
  counts = Hash.new(0)
  ARGV.sort.each do |file|
    text = File.binread(file).force_encoding("UTF-8")
    counts[:files] += 1
    rows = Navigation.scan(text)
    unless rows
      counts[:parse_errors] += 1
      next
    end
    sha = Digest::SHA256.hexdigest(text)
    rows.each do |row|
      counts[:sites] += 1
      counts[:direct_nil] += 1 if row[:direct_nil]
      counts[:chained] += 1 if row[:operators].size > 1
      puts JSON.generate(row.merge(file:, sha:, premise: "evaluated_receiver_nil"))
    end
  end
  warn counts.inspect
end
