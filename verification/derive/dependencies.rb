# frozen_string_literal: true

module Dependencies
  # Only generated slots have ids. Baseline facts remain premises.
  def connect
    by_owner = @plans.values.group_by { _1[:owner].first }
    @plans.each_value do |p|
      owner = p[:owner].first
      local = by_owner.fetch(owner)
      inputs = local.select { _1[:owner] == p[:owner] && _1[:slot] < p[:slot] }
      links = []
      if p[:via].include?("lastAssignment")
        links << p[:deps].grep(%r{^argument/}).fetch(0).delete_prefix("argument/")
      elsif p[:rule] == "adjusted" || p[:rule] == "optionalAdjust"
        links.concat(inputs.map { _1[:id] })
        links.concat(local.select { _1[:owner].last == :rate }.map { _1[:id] })
      elsif p[:rule] == "constructor" && p[:body].include?(".min_by ")
        links.concat(local.select { _1[:rule] == "adjusted" }.map { _1[:id] })
        links.concat(local.select { _1[:owner].last == :initialize && !_1[:via].include?("lastAssignment") }.map { _1[:id] })
      elsif p[:rule] == "integerProduct" && p[:body].include?("RATES.fetch")
        links.concat(inputs.map { _1[:id] })
        links.concat(local.select { _1[:owner].last == :initialize && !_1[:via].include?("lastAssignment") }.map { _1[:id] })
      elsif %w[column associationTarget].include?(p[:rule]) && p[:body].include?("@")
        links.concat(local.select { _1[:owner].last == :initialize && _1[:rule] == "receiverSet" &&
          !_1[:via].include?("lastAssignment") }.map { _1[:id] })
      elsif p[:rule] == "predicate" && p[:via].include?("forward")
        links.concat(inputs.select { _1[:fact] == "bool" }.map { _1[:id] })
      elsif p[:rule] == "comparison"
        links.concat(inputs.select { _1[:rule] == "kernelGuard" }.map { _1[:id] })
      end
      if p[:rule] == "column"
        links.concat(inputs.select { _1[:rule] == "receiverSet" }.map { _1[:id] })
      end
      p[:needs] = links.uniq
    end
  end
end
