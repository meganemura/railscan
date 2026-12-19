require_relative "fixtures"
require_relative "paths"

facts = Late::REQUIRED + [Late::FORWARD]
tally = Hash.new(0)
["each","try!(:each)"].each do |call|
  corpus(call).each_with_index do |src,i|
    [:immediate,:delayed,:replay].product([1,2,3],[true,false]).each do |kind,n,unwrap|
      host = Late.host(kind).sub("result << self << self","result" + " << self"*n)
      host = host.sub("result = result.first if result.first.is_a?(Array); ","") unless unwrap
      proof = LatePaths.new(src,host).check(facts:)
      out = exercise(src,host)
      safe = out.any? && out.all?(:ticket)
      raise [src,host,proof,out].inspect unless proof[:keep] == safe
      tally[[kind,n,unwrap]] += 1 if safe && call == "each"
      puts JSON.generate(proof.merge(i:,kind:,n:,unwrap:,out:))
    end
    [:binding,:both].each do |kind|
      h = Late.host(kind)
      raise unless LatePaths.new(src,h).check(facts:)[:gaps] == [:frame_access] && exercise(src,h).include?(:outside)
    end
    base = Late.host(:discard)
    [base.sub("yield :ok","yield :ok; unknown"),base.sub("def fire","def more; end; def fire"),
     base.sub("yield :ok","yield :ok; @saved = binding"),base.sub("nil","other.send(:fire)")].each do |h|
      raise if LatePaths.new(src,h).check(facts:)[:keep]
    end
  end
end
warn tally.inspect
