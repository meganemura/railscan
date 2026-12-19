# frozen_string_literal: true
require "digest"
require "prism"

# Rebuild the slice of boot evidence used by one projection. This
# supplements the checker's site resolution. It cannot replace it.
module PermitDependencies
  module_function

  def check(site,probe,source,client)
    targets = probe.fetch("targets")
    api = site.fetch(:api)
    paths = site.fetch(:paths)
    return [:boot] unless probe.fetch("pid") == api.fetch(:process) && probe.fetch("raw") == api.fetch(:raw)
    return [:source] unless paths.any? && paths.all? { _1[:source] == Digest::SHA256.hexdigest(source) &&
      _1[:client] == Digest::SHA256.hexdigest(client) }
    owner = paths.first.fetch(:owner)
    controller = Prism.parse(client).value.statements.body.first.constant_path.slice
    edges = paths.flat_map { _1.fetch(:edges) }
    errors = []
    constructor = targets["#{owner}.new"]
    errors << :constructor unless constructor && constructor.values_at("owner","original","location") == ["Class","new",nil]
    local = ["#{owner}#initialize"]
    local << site[:formal][:target].delete_prefix("::") if site[:formal]
    local << site[:map][:via][:target].delete_prefix("::") if site.dig(:map,:via)
    (site.fetch(:hits)+site.fetch(:chain)).each do |_,target|
      key = target.delete_prefix("::")
      local << key if key.start_with?("#{owner}#","#{controller}#")
    end
    local.uniq.each do |key|
      klass,name = key.split("#",2)
      method = targets[key]
      text = klass == owner ? source : client
      copied = site.fetch(:aliases)[name] if klass == owner
      original = copied ? copied.fetch("original") : name
      loc = method && method["location"]
      unless method && method.values_at("owner","original") == [klass,original] &&
          loc && loc["local"] && loc["sha"] == Digest::SHA256.hexdigest(text)
        errors << key
        next
      end
      methods = Prism.parse(text).value.statements.body.first.body.body.grep(Prism::DefNode)
      errors << key unless methods.one? { !_1.receiver && _1.name.to_s == original && _1.location.start_line == loc["line"] } &&
        (!copied || copied["line"] == loc["line"])
    end
    if edges.any? { _1[:filter] }
      errors << :table unless probe["scalars"] == api.fetch(:table)
      {"#{controller}#params"=>"ActionController::StrongParameters",
       "ActionController::Parameters#permit"=>"ActionController::Parameters",
       "ActionController::Parameters#[]"=>"ActionController::Parameters"}.each do |key,expected|
        method = targets[key]
        errors << key unless method && method.values_at("owner","original") == [expected,key.split("#").last] &&
          method.dig("location","sha") == api.fetch(:source)
      end
    end
    errors
  end
end

module PermitDependencies
  def self.withdrawals(sites,probe,source,client)
    targets = probe.fetch("targets")
    variants = {"boot" => probe.merge("raw"=>nil),"table" => probe.merge("scalars"=>nil)}
    targets.each_key do |name|
      variants[name] = probe.merge("targets"=>targets.merge(name=>nil))
    end
    variants.transform_values do |changed|
      sites.filter_map do |site|
        site.fetch(:method) unless check(site,changed,source,client).empty?
      end
    end
  end
end
