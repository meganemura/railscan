module ReturnBoundary
  def self.check(rows,dir,out)
    raw,effective=JSON.parse(File.read("#{dir}/effective.json"))
    raise unless raw==effective && raw.size==613
    evidence={}
    rows.each do |r|
      i=r.fetch("line")
      next unless i==357 || r["decoded"]=="void"
      owner,single,name,slot=r.fetch("key")
      raise unless [single,slot,r["status"]]==["false","return","unknown"]
      wanted=i==357 ? ["fingerprint","::String"] : ["initialize","void"]
      raise unless [name,r["decoded"]]==wanted
      ms=effective.select do |m|
        key,decl=JSON.parse(m.fetch("key"))
        JSON.parse(key)==[r["path"],owner,single,name] &&
          decl==(i==357 ? "::Leaf::_Record" : owner)
      end
      raise i.to_s unless ms.one? && ms.first.fetch("branches").one? &&
        RBS::Parser.parse_method_type(ms.first["branches"].first).type.return_type.to_s==wanted.last
      evidence[i]=[r["key"],ms.first,i==357 ? :conditional_digest : :discarded]
    end
    raise unless evidence.keys==[248,293,332,357,445,582,652,836]
    File.write("#{out}/boundary.json",JSON.pretty_generate(evidence))
    p evidence.values.map(&:last).tally
  end
end
