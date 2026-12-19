require "prism"
require "json"
require "digest"

# Enumerate direct lexical constructor entries, never certify closure from this list.
module Constructor230
  def self.scan(root, report)
    groups = Hash.new { |h,k| h[k]=[] }
    analyzed = JSON.parse(File.read("#{root}/#{report}.json")).fetch("files").group_by { _1.fetch("path") }
    Dir.glob("app/**/*.rb",base:root).sort.each do |path|
      src = File.read("#{root}/#{path}")
      parsed = Prism.parse(src)
      raise path unless parsed.success?
      pending = [parsed.value]
      until pending.empty?
        call = pending.pop
        pending.concat(call.compact_child_nodes)
        next unless call.is_a?(Prism::CallNode) && call.name == :new
        args = call.arguments&.arguments
        next unless args&.one? && args.first.is_a?(Prism::CallNode) && args.first.name == :class &&
          args.first.receiver.is_a?(Prism::SelfNode)
        file = analyzed.fetch(path)
        raise path unless file.one?
        facts = [call,args.first].map do |n|
          loc = n.location
          found = file.first.fetch("calls").select do |c|
            c["method_name"] == n.name.to_s &&
              c["start"].values_at("line","column") == [loc.start_line,loc.start_column] &&
              c["end"].values_at("line","column") == [loc.end_line,loc.end_column]
          end
          found.one? ? found.first.slice("kind","start","end","method_name","receiver_type","method_decls","return_type") : nil
        end
        constructor, host = facts
        reason = if facts.any? { |c| !c || c["kind"]!="typed" || !c["method_decls"]&.one? }
          "missing_or_multiple"
        elsif !host["return_type"].match?(/\Asingleton\(::[\w:]+\)\z/) ||
            constructor["receiver_type"]!="singleton(#{constructor["return_type"]})"
          "open_owner"
        end
        groups[call.receiver&.slice] << {path:, sha:Digest::SHA256.hexdigest(src),line:call.location.start_line,
          text:call.slice,facts:,reason:,requires:%w[exact_runtime_host standard_class lookup_epoch constant_epoch]}
      end
    end
    groups
  end
end
