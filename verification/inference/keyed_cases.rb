module KeyedCases
  SOURCE = <<~APP
    class Options
      def safe(x)
        h = {"safe"=>1, "v"=>x}
        h.fetch("safe")
      end
      def updated(x)
        h = {"v"=>x}
        ref = h
        ref["v"] = "yes"
        h["v"]
      end
      def copied(x)
        h = {"v"=>1}
        ref = h.dup
        ref["v"] = x
        h.fetch("v")
      end
      def optional(x)
        h = {}
        h[:key] = :active if x
        h[:key]
      end
      def required(x)
        h = {}
        h[:key] = :active if x
        h.fetch(:key)
      end
      def choice(x)
        h = {k: x, value: (x ? 1 : "no")}
        h.fetch(:value)
      end
      def conditional(x)
        h = {"k"=>1,"v"=>(x ? x : 2)}
        h.fetch("v")
      end
      def other(x)
        h = {"k"=>1}
        h["v"] = x
        h.fetch("v")
      end
    end
  APP
end
