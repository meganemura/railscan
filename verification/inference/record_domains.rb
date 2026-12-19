# frozen_string_literal: true

# Demand from a block consumer reaches the record, the constructor, the
# element of the enumerable and the parameter supplying the enumerable.
module RecordDomains
  def record_flows
    facts = JSON.parse(File.read("#{@root}/.sigfactory/facts.json"))
    records = facts["namespaces"].select { _1.dig("record","kind") == "data" }
    rows.each do |r|
      next unless r[:key][1] == :singleton && r[:params].size == 2
      m = /\A(\w+)\.map \{ new\((\w+), _1\) \}\.min_by \{ _1\.(\w+)\((\w+): (\w+)\.(\w+)\) \}\z/.match(r[:body].to_s)
      next unless m && m[2] == m[5] && m[2] == r[:params].first
      callee = member(r,m[3])
      next unless callee && callee[:params].include?("#{m[4]}:")
      matches = records.select { _1["record"]["fields"].include?(m[6]) }
      next unless matches.one?
      record = "::#{matches.first.fetch('name')}"
      init = rows.find { _1[:key] == [record,:instance,:initialize] && _1[:body] == "super" }
      target = member(r,"initialize")
      next unless init && target && target[:params].size >= 2
      idx = init[:params].index { _1.match?(/\A#{Regexp.escape(m[6])}: :\w+\z/) }
      next unless idx && deps.any? { _1[:id].first == callee[:key] && _1[:type] == "::Symbol" }
      evidence = [r[:sha],init[:sha],target[:sha],callee[:key],"boot Data catalogue complete for this input",
                  "standard map, new and min_by", "all supplied discriminator values are symbols",
                  "Data constructor forwards keyword values and reader returns field"]
      change(init,param(init,idx),"::Symbol","record reader",evidence)
      change(r,param(r,0),record,"record consumer",evidence)
      change(target,param(target,0),record,"constructor forwarding",evidence + ["external constructor shares this domain"])
      key = /\A(\w+) = (\w+)\.keys\z/.match(r[:params].last)
      next unless key && key[1] == m[1]
      source = File.read("#{@root}/#{r[:path]}")
      maps = Prism.parse(source).value.statements.body.grep(Prism::ClassNode).flat_map do |c|
        next [] unless "::#{c.constant_path.slice}" == r[:key][0]
        c.body.body.grep(Prism::ConstantWriteNode).select { _1.name.to_s == key[2] }
      end
      next unless maps.one?
      value = maps.first.value
      next unless value.is_a?(Prism::CallNode) && value.name == :freeze && value.receiver.is_a?(Prism::HashNode)
      pairs = value.receiver.elements
      next unless pairs.any? && pairs.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::StringNode) }
      next unless target[:params][1].match?(/\A\w+ = "[^"]*"\z/)
      evidence = evidence + ["supplied lists have default Array[String] domain", "all constructor inputs agree with block call and default"]
      change(r,param(r,1),"::Array[::String]","frozen keys",evidence)
      change(target,param(target,1),"::String","map element",evidence)
      target[:params].each_with_index do |p,i|
        flag = /\A(\w+): (?:true|false)\z/.match(p)
        next unless flag && target[:body].lines.any? { _1.strip == "@#{flag[1]} = #{flag[1]}" }
        uses = rows.select { _1[:key].first == r[:key].first && _1[:body].to_s.include?("@#{flag[1]} ?") }
        next if uses.empty?
        change(target,param(target,i),"bool","stored flag",evidence + uses.map { _1[:key] } + ["boolean flag profile"])
      end
    end
  end
end
