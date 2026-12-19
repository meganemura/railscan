require_relative "map_observation"
def trace(body)
  tree = Prism.parse("class Client\n def consume\n#{body}\n end\nend")
  raise unless tree.success?
  MapObservation.trace(tree.value.statements.body.first,:rows)
end
raise unless trace("x = rows; y = x; x = nil; y.map(&:id)").first[:chain].size == 3
raise unless trace("rows.map(&:id)").first[:chain].size == 1
["x", "return x", "escape(x)", "@list = x", "x << nil", "x.map { |r| x.clear }",
 "x.map(&:id); x", "x.map(&:id); y = x", "x.each(&:id)", "x.map(&:id); send(:rows)",
 "y = x; y = []; y.map(&:id)", "y = x; yield y", "x.map(&:id); @sink = rows"].each do |body|
  raise body if trace("x = rows; "+body)
end
def forwarded(call:"collect(x)",access:"private :collect",body:"items.map(&:id)",extra:"")
  source = <<~APP
    class Client
      def consume
        x = rows
        #{call}
      end
      def collect(items)
        #{body}
      end
      #{access}
      #{extra}
    end
  APP
  tree = Prism.parse(source)
  raise unless tree.success?
  MapObservation.trace(tree.value.statements.body.first,:rows)
end
raise unless forwarded.first.dig(:forward,:callee) == :collect
raise if forwarded(access:"")
raise if forwarded(extra:"def leak; collect(other); end")
raise if forwarded(body:"@retained = items; items.map(&:id)")
raise if forwarded(call:"collect(x); 1")
raise if forwarded(body:"items.map { |r| items.clear }")
raise if trace("x = rows; y = x.map(&:id); nil").first[:terminal]
