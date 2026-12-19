# frozen_string_literal: true

# A requirement on clients, distinct from an observation about clients.
# Propagate supported domains through view mixins and known delegates.
module InputProfiles
  def profiles
    facts = JSON.parse(File.read("#{@root}/.sigfactory/facts.json"))
    @requests = Hash.new { |h,k| h[k] = [] }
    @links = []
    external_inputs(facts) unless ENV["NO_EXTERNAL"]
    rows.each do |r|
      next unless r[:types][0] == "untyped" && r[:params].any?
      params = r[:params]
      first = params.first
      body = r[:body].to_s
      call = /\Aformat\("([^"]*)", (\w+)\)\z/.match(body)
      if call && call[2] == first && call[1].scan(/%./) == ["%d"]
        request(r,0,"::Integer","decimal formatter",["integer input branch for %d"])
      end
      if body.include?("Integer(#{first}, exception: false)") && first.match?(/\A\w+\z/)
        request(r,0,"(::int | ::_ToI)","Kernel.Integer",["typed overload with exception: bool; exclude untyped fallback"])
      end
      if body.match?(/\bString\(#{Regexp.escape(first)}\)/) && first.match?(/\A\w+\z/)
        request(r,0,"(::string | ::_ToS)","Kernel.String",["core signature string | _ToS"])
      end
      if params[1] && first.match?(/\A\w+\z/) && (opt = /\A(\w+) = nil\z/.match(params[1])) &&
          body.include?("[#{opt[1]}, #{first}].compact.join(")
        [0,1].each { request(r,_1,"::_ToS?","compact then join",["nil or normal string conversion; no nested arrays"]) }
      end
      if first.match?(/\A\w+:\z/) && body == "super"
        ns = facts["namespaces"].find { "::#{_1['name']}" == r[:key][0] }
        field = first.delete_suffix(":")
        if ns&.dig("record","kind") == "data" && ns["record"]["fields"].include?(field)
          used = rows.select { _1[:key].first == r[:key].first && _1[:body].to_s.match?(/\A#{field} [<>]=? \d+\z/) }
          request(r,0,"::Numeric","ordered record field",used.map { _1[:key] } + ["numeric input profile"]) unless used.empty?
        end
      end
      next unless first.match?(/\A\w+\z/)
      views = facts.fetch("views").select { _1["helpers"].include?(r[:key].first.delete_prefix("::")) }
      r[:node].body&.breadth_first_search do |n|
        if n.is_a?(Prism::CallNode) && n.arguments&.arguments&.one? && n.arguments.arguments.first.slice == first &&
           !n.receiver && !views.empty?
          defs = views.map do |v|
            rows.select { |other| v["helpers"].include?(other[:key][0].delete_prefix("::")) &&
              other[:key][1..] == [:instance,n.name] && other[:params].size == 1 }
          end
          if defs.all?(&:one?) && defs.flatten.uniq.one?
            @links << [r,defs.first.first,views.map { _1["owner"] }]
          end
        end
        false
      end
    end
    # Reachability of primitive requirements, even when a cycle is present.
    loop do
      added = false
      @links.each do |src,dst,owners|
        @requests[dst[:key]].dup.each do |i,t,rule,proof|
          next unless i.zero?
          next if @requests[src[:key]].any? { _1[0] == 0 && _1[1] == t }
          request(src,0,t,"view input", [owners,dst[:key],dst[:sha],rule,proof,"listed view dispatch is exhaustive"])
          added = true
        end
      end
      break unless added
    end
    rows.each do |r|
      @requests[r[:key]].group_by(&:first).each do |i,group|
        next unless group.map { _1[1] }.uniq.one? && r[:types][i] == "untyped"
        type = group.first[1]
        change(r,param(r,i),type,"conditional input",group)
      end
    end
  end

  def request(row,i,type,rule,proof)
    @requests[row[:key]] << [i,type,rule,proof]
  end
end
