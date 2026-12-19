# Additional lower bound from flat literal class declarations. Never complete:
# aliases, nested scopes, dynamic classes and code outside this input remain open.
require "prism"
require "set"
module SourceRoots
  def self.inventory(files, base)
    parents = {}
    files.each_value do |text|
      parsed = Prism.parse(text)
      return :invalid_source unless parsed.success?
      parsed.value.statements.body.each do |node|
        return :unsupported unless Prism::ClassNode === node && Prism::ConstantReadNode === node.constant_path
        name = node.constant_path.name.to_s
        return :ambiguous if parents.key?(name)
        parent = node.superclass
        return :unsupported unless Prism::ConstantReadNode === parent || name == base
        parents[name] = parent&.slice
      end
    end
    return :missing_base unless parents.key?(base)
    found = Set[base]
    loop do
      n = found.size
      parents.each { |name, parent| found << name if found.include?(parent) }
      return parents.keys.select { found.include?(_1) }.map { "::#{_1}" } if n == found.size
    end
  end

  def self.compare(files, base, controllers, namespaces)
    required = inventory(files, base)
    return required unless Array === required
    reports = [controllers.map { _1.fetch("name") }, namespaces.map { "::#{_1.fetch('name')}" }]
    return :duplicate if reports.any? { _1.size != _1.uniq.size }
    required - reports.reduce(:&)
  end
end
