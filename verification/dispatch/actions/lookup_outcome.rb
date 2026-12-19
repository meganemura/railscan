# Hypotheses for a direct nullable lookup and two subsequent reads.
# Do not confuse the exceptional send with interception at its caller.
module LookupOutcome
  def self.classify(path,proof)
    unknown={result:"unknown",handler:"unknown",at:nil}
    return unknown unless proof.include?(:dispatch)
    if path==:value
      return unknown unless proof.include?(:text)
      return {result:"String",handler:"not_applicable",at:nil}
    end
    return unknown unless proof.include?(:nil_missing)
    site={missing_node: :attributes,missing_attr: :text}.fetch(path)
    caught=if proof.include?(:local)
      "local"
    elsif proof.include?(:caller) && proof.include?(:closed)
      "caller"
    else
      "unknown"
    end
    {result:"NoMethodError",handler:caught,at:site}
  end
end
