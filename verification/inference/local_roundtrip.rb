# frozen_string_literal: true
require_relative "roundtrip_reader"

# A witness belongs to one straight-line allocation chain, never to the class.
module LocalRoundtrip
  module_function
  def nodes(n)
    all = [n]
    all.each { all.concat(_1.compact_child_nodes) }
    all
  end

  def trace(body,owner,reader,encode,decode)
    values = {}
    results = []
    body.body.each do |stmt|
      write = Prism::LocalVariableWriteNode === stmt
      expr = write ? stmt.value : stmt
      call = Prism::CallNode === expr && !expr.block && !expr.safe_navigation?
      receiver = expr.receiver if call
      args = expr.arguments&.arguments.to_a if call
      label = expr.name.to_s if call
      get = ->(n) { values[n.name] if Prism::LocalVariableReadNode === n && n.depth.zero? }
      at = expr.location.start_offset
      origin = nil
      if write && call && receiver&.slice==owner && label=="new" && args.one? && Prism::StringNode === args.first
        origin = [:direct,[at]]
      elsif write && call && label==encode && args.empty? && get.call(receiver)&.first==:direct
        origin = [:encoded,get.call(receiver).last+[at]]
      elsif write && call && receiver&.slice==owner && label==decode && args.one? && get.call(args.first)&.first==:encoded
        origin = [:restored,get.call(args.first).last+[at]]
      else
        # Unknown effects kill every live alias. Only read simple arguments
        # of a send with no earlier effectful argument or receiver.
        if call && !receiver
          args.each do |a|
            break unless Prism::CallNode === a && a.name.to_s==reader && !a.arguments && !a.block && !a.safe_navigation?
            value = get.call(a.receiver)
            break unless value && %i[direct restored].include?(value.first)
            results << {kind:value.first,edges:value.last+[a.location.start_offset],type:"::String"}
          end
        end
        values.clear
      end
      values[stmt.name] = origin if write && origin
    end
    results
  end
end

if $PROGRAM_NAME==__FILE__
  app,ledger,out = ARGV
  d = JSON.parse(File.read(ledger))
  entries = d["evidence"].select { |e| e.dig("origin","closed_history")==false && e["key"].last==e.dig("origin","encode") }
  raise unless entries.one?
  e = entries.first
  owner = e["key"].first
  path = e["origin"]["path"]
  witnesses = []
  held = []
  sources = d["sources"].to_h do |p,h|
    src = File.read(File.join(app,p))
    raise p unless Digest::SHA256.hexdigest(src)==h
    [p,src]
  end
  cls = Prism.parse(sources.fetch(path)).value.statements.body.first
  reader,encode,_,_,decode = RoundtripReader.shape(cls)
  raise unless reader && cls.constant_path.slice==owner
  sources.each do |p,text|
    next unless p.end_with?(".rb") && text.include?(owner)
    tree = Prism.parse(text)
    raise p unless tree.success?
    nodes = LocalRoundtrip.nodes(tree.value)
    rows = nodes.grep(Prism::StatementsNode).flat_map { LocalRoundtrip.trace(_1,owner,reader,encode,decode) }
    rows.each { witnesses << _1.merge(path:p) }
    seen = rows.select { _1[:kind]==:restored }.map { _1[:edges][-2] }
    nodes.grep(Prism::CallNode).each do |n|
      next unless n.receiver&.slice==owner && n.name.to_s==decode && !seen.include?(n.location.start_offset)
      held << [p,n.location.start_offset,"no local producer-to-reader proof"]
    end
  end
  report = {boot:d["boot"],ledger:Digest::SHA256.file(ledger).hexdigest,owner:,reader:,witnesses:,held:,
    assumes:"normal completion of exact same-purpose String roundtrip; standard allocation, effect-free reader, no external mutation. Revoke on reassignment, unknown effect, changed codec or lookup. External restores stay open."}
  File.write(out,JSON.pretty_generate(report))
  p [witnesses,held]
end
