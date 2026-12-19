# frozen_string_literal: true

require "prism"
require "digest"
require "json"

# A hypothesis about entry values, never a declaration for the application.
class RailsFlow
  attr_reader :sources, :models, :edges

  def initialize(root, pattern: "app/**/*.rb")
    @sources = {}
    @edges = []
    @belongs = {}
    @models = JSON.parse(File.read("#{root}/.sigfactory/facts.json")).fetch("models").to_h do |m|
      m.fetch("associations").each do |link|
        next unless link["macro"] == "belongs_to" && link["model"]
        @belongs[[m["name"],link["name"]]] = link["model"]
      end
      fields = m.fetch("attributes").map { _1.fetch("name") }
      links = m.fetch("associations").flat_map { _1.values_at("name", "ids") }.compact
      [m.fetch("name"), fields | links]
    end
    Dir.glob(pattern, base: root).sort.each do |path|
      src = File.read(File.join(root, path))
      sources[path] = Digest::SHA256.hexdigest(src)
      tree = Prism.parse(src)
      raise path unless tree.success?
      walk(tree.value, "", path)
    end
  end

  def walk(node, owner, path)
    if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
      owner = [owner, node.constant_path.slice].reject(&:empty?).join("::")
      defs = node.body.is_a?(Prism::StatementsNode) ? node.body.body.grep(Prism::DefNode).reject(&:receiver) : []
      inputs = {}
      expected = []
      uses = Hash.new { |h,k| h[k] = [] }
      defs.each do |d|
        next unless d.body
        args = (d.parameters&.requireds || []).grep(Prism::RequiredParameterNode).map(&:name)
        key = ->(name) { [owner,d.name.to_s,name.to_s] }
        d.body.breadth_first_search do |n|
          if n.is_a?(Prism::InstanceVariableWriteNode) && d.name == :initialize &&
             n.value.is_a?(Prism::LocalVariableReadNode) && args.include?(n.value.name)
            inputs[n.name] = [key.call(n.value.name),n.location.start_line]
          elsif n.is_a?(Prism::CallNode) && n.name == :where && n.receiver.is_a?(Prism::ConstantReadNode)
            n.arguments&.arguments&.grep(Prism::KeywordHashNode)&.each do |kw|
              kw.elements.grep(Prism::AssocNode).each do |pair|
                next unless pair.key.is_a?(Prism::SymbolNode) && pair.value.is_a?(Prism::InstanceVariableReadNode)
                link = [n.receiver.slice,pair.key.unescaped]
                model = @belongs[link]
                expected << [pair.value.name,d.name,n.location.start_line,link,model] if model
              end
            end
          elsif n.is_a?(Prism::CallNode) && !n.safe_navigation? && !n.arguments && !n.block
            recv = n.receiver
            target = case recv
                     when Prism::InstanceVariableReadNode then recv.name
                     when Prism::LocalVariableReadNode then key.call(recv.name) if args.include?(recv.name)
                     end
            uses[target] << [d.name,n.name.to_s,n.location.start_line] if target
          end
          false
        end
      end
      expected.each do |target,method,site,link,model|
        param, line = inputs[target]
        next unless param && uses.key?(target) && models.key?(model)
        edges << {param:, path:, line:, target:, sites: [[method,"where",site]], belongs_to: link, domain: [model]}
      end
      uses.each do |target, sites|
        param, line = target.is_a?(Array) ? [target,nil] : inputs[target]
        next unless param
        names = sites.map { _1[1] }.uniq
        domain = models.select { |_,ms| (names - ms).empty? }.keys.sort
        edges << {param:, path:, line:, target:, sites:, domain:}
      end
    end
    return if node.is_a?(Prism::DefNode)
    node.compact_child_nodes.each { walk(_1, owner, path) }
  end

  def hypotheses
    result = Hash.new { |h,k| h[k] = {} }
    edges.group_by { _1[:param] }.each do |(owner,method,name),rows|
      choices = rows.map { _1[:domain] }.reduce(:&)
      next if rows.none? { !_1[:belongs_to] && !_1[:domain].empty? } || choices.empty? || choices.length == models.length
      result[[owner,method]][name] = choices.map { "::#{_1}" }.join(" | ")
    end
    result
  end
end
