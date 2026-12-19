# frozen_string_literal: true
require "prism"
require "digest"

# A conditional transducer for the first positional slot of an ActiveJob.
# Compare parsed syntax, retaining every intervening call as a premise.
class DeliveryCallbacks
  def initialize(root)
    @root = root
    @classes = Hash.new { |h,k| h[k] = [] }
    Dir["#{root}/app/**/*.rb"].each do |path|
      parsed = Prism.parse_file(path)
      raise path unless parsed.success?
      parsed.value.statements.body.grep(Prism::ClassNode).each do |node|
        @classes[node.constant_path.slice.delete_prefix("::")] << [path,node]
      end
    end
  end

  def identify(chain)
    transforms = []
    chain.take_while { _1 != "ActiveJob::Base" }.each do |name|
      definitions = @classes[name]
      return {blocked:"unknown or reopened class",name:} unless definitions.size == 1
      path,node = definitions.first
      nodes = [node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      hooks = nodes.grep(Prism::CallNode).select { %i[around_perform before_perform set_callback skip_callback].include?(_1.name) }
      hooks.each do |hook|
        parsed = (parse(hook) if Prism::StatementsNode === node.body && node.body.body.include?(hook))
        return {blocked:"unsupported callback",name:} unless parsed
        transforms << parsed.merge(name:,path:path.delete_prefix("#{@root}/"),sha:Digest::SHA256.file(path).hexdigest,line:hook.location.start_line)
      end
    end
    return {blocked:"callback ordering"} if transforms.size > 1
    transforms.first || {identity:true}
  end

  def parse(hook)
    return unless hook.name == :around_perform && !hook.receiver && !hook.arguments
    b = hook.block
    return unless Prism::BlockNode === b && Prism::BlockParametersNode === b.parameters
    params = b.parameters.parameters
    return unless params && params.requireds.size == 2 && params.requireds == params.compact_child_nodes && b.parameters.locals.empty?
    return unless params.requireds.all? { Prism::RequiredParameterNode === _1 }
    job,run = params.requireds.map(&:name)
    return unless Prism::StatementsNode === b.body && b.body.body.size >= 4
    read,assign,write,*rest = b.body.body
    return unless [read,assign].all? { Prism::LocalVariableWriteNode === _1 }
    raw,record = read.name,assign.name
    return unless [raw,record,job,run].uniq.size == 4
    return unless read.value.slice == "#{job}.arguments[0]" && write.slice == "#{job}.arguments[0] = #{record}"
    branch = assign.value
    return unless Prism::IfNode === branch && branch.predicate.slice == "#{raw}.is_a?(Integer)"
    return unless Prism::ElseNode === branch.subsequent && branch.subsequent.statements&.body&.map(&:slice) == [raw.to_s]
    return unless branch.statements&.body&.size == 1
    lookup = branch.statements.body.first
    return unless Prism::CallNode === lookup && Prism::ConstantReadNode === lookup.receiver
    model = lookup.receiver.slice
    return unless lookup.slice == "#{model}.find(#{raw})" && rest.pop&.slice == "#{run}.call"
    observers = rest.map do |call|
      return unless Prism::CallNode === call && Prism::ConstantPathNode === call.receiver && !call.block
      args = call.arguments&.arguments
      return unless args&.size == 1 && Prism::KeywordHashNode === args.first
      return unless args.first.elements.all? do |pair|
        Prism::AssocNode === pair && Prism::SymbolNode === pair.key && Prism::CallNode === pair.value &&
          pair.value.receiver&.slice == record.to_s && !pair.value.arguments && !pair.value.block
      end
      call.slice
    end
    {model:"::#{model}",observers:,slot:0,rule:"Integer => find on normal exit; other inputs unchanged"}
  end

  def self.apply(rule,domains,models)
    return Array.new(domains.size) if rule[:blocked]
    return domains if rule[:identity]
    return Array.new(domains.size) unless models.include?(rule[:model])
    result = domains.dup
    if domains.first
      result[0] = domains.first.split(" | ").map { _1 == "::Integer" ? rule[:model] : _1 }.uniq.sort.join(" | ")
    end
    result
  end
end
