require "digest"
require "json"

# Evidence is rebuilt by the caller's domain checker, never accepted
# from a previous successful round. Roots are independently enumerated.
module DispatchGate
  module_function
  def digest(x) = Digest::SHA256.hexdigest(JSON.generate(x))
  def check(site:,epoch:,roots:,closed:,inputs:,&verify)
    gaps = []
    gaps << :epoch unless Integer === epoch && epoch >= 0
    gaps << :inventory unless closed == true && roots.any? && roots.uniq.size == roots.size &&
      roots.sort == inputs.keys.sort
    rows = roots.uniq.sort.map do |key|
      raw = inputs[key]
      result = raw && verify.call(raw)
      reasons = result && result[:gaps]
      gaps << [:unverified,key] unless result && result[:keep] == true && reasons == []
      [key,digest(raw),result]
    end
    {site:,epoch:,roots:,closed:,rows:,gaps:,keep:gaps.empty?}
  end

  # Rerun, even on a digest match. An epoch is supplied by a trusted
  # invalidation owner, never inferred from equality of lookup samples.
  def current?(old,**args,&block)
    fresh = check(**args,&block)
    fresh[:keep] && old == fresh
  end
end
