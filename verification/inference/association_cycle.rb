# frozen_string_literal: true
require_relative "reader_boot"
require_relative "collection_map"
require_relative "array_consumers"

module AssociationCycle
  module_function

  def lower(klass,fn,path,models,evidence,probes,rejections)
    entry = ReaderBoot.resolve(klass,fn.name)
    reject = lambda do |node,reason,action|
      loc = Prism::Location === node ? node : node.location
      rejections[[klass.name,fn.name]] = {path:,line:loc.start_line,byte:loc.start_offset,
        expression:node.slice,reason:,action:}
      nil
    end
    unless entry && entry.owner == klass && entry.source_location == [path,fn.location.start_line]
      return reject.call(fn.name_loc,:changed_definition,:refresh_dispatch)
    end
    return unless Prism::StatementsNode === fn.body
    bind = fn.body.body.first
    return unless Prism::LocalVariableWriteNode === bind && ReaderCycle.plain?(bind.value)
    read = bind.value
    rows = models[klass.name]
    return unless rows&.one?
    model = rows.first
    columns = model.fetch("attributes").select { _1["name"] == read.name.to_s }
    return reject.call(read,:missing_or_ambiguous_column,:refresh_schema) unless columns.one?
    col = columns.first
    return reject.call(read,:custom_type,:require_decoder) unless col["type"].to_s.start_with?("ActiveRecord::","ActiveModel::")
    return reject.call(read,:reader_override,:inspect_reader_body) unless ReaderBoot.resolve(klass,read.name)&.owner.equal?(klass.send(:generated_attribute_methods))
    return reject.call(read,:missing_read_contract,:check_attribute_contract) unless col["reads"]&.match?(/\A::(?:Integer|String)\??\z/)
    hits = {read.location.start_offset=>{reader:read.name,type:col["reads"].delete_suffix("?")+"?"}}
    ReaderCycle.equation(fn,hits) do |type,tail|
      return unless Prism::CallNode === tail && !tail.arguments && !tail.block
      receiver = tail.receiver
      selector = nil
      unless ReaderCycle.plain?(receiver)
        return unless Prism::CallNode === receiver && ReaderCycle.plain?(receiver.receiver)
        return if receiver.arguments || receiver.block || receiver.safe_navigation?
        return unless [:first,:last,:take].include?(receiver.name)
        selector = receiver.name
        receiver = receiver.receiver
      end
      link = receiver.name
      associations = model.fetch("associations").select { _1["name"] == link.to_s }
      return unless associations.one?
      assoc = associations.first
      return if assoc["held"]
      if selector
        return unless assoc["collection"] && assoc["macro"] == "has_many"
      else
        return if assoc["collection"] || !%w[has_one belongs_to].include?(assoc["macro"])
      end
      implementation = ReaderBoot.resolve(klass,link)&.owner
      return unless implementation.equal?(klass.send(:generated_association_methods))
      owner = implementation.name
      reflection = klass.reflect_on_association(link)
      return unless reflection && !reflection.polymorphic? && reflection.klass.name == assoc["model"] && reflection.macro.to_s == assoc["macro"]
      finder = nil
      if selector
        proxy = probes[[klass,link]]
        return unless proxy.is_a?(ActiveRecord::Associations::CollectionProxy)
        return unless proxy.proxy_association.reflection.equal?(reflection)
        implementation = proxy.method(selector).owner
        return unless [ActiveRecord::FinderMethods,ActiveRecord::Associations::CollectionProxy].any? { implementation.equal?(_1) }
        finder = implementation.name
      end
      dep = [assoc["model"],tail.name]
      evidence << {definition:entry.source_location,col:,assoc:,owner:,selector:,finder:,dep:,site:tail.location.start_offset,safe:tail.safe_navigation?}
      values = [type.delete_suffix("?")]
      values << "nil" if tail.safe_navigation?
      Inference::Equation.new(values,[dep],[])
    end
  end

  def solve(paths,facts,probes:{})
    digest,models = ReaderBoot.index(facts)
    graph = {}
    rejections = {}
    projections = {}
    consumers = {}
    evidence = []
    sources = {}
    paths.each do |klass,path|
      source = File.read(path)
      sources[path] = Digest::SHA256.hexdigest(source)
      tree = Prism.parse(source)
      raise unless tree.success?
      tree.value.statements.body.group_by(&:name).each do |name,defs|
        key = [klass.name,name]
        projections[key] = CollectionMap.edge(klass,defs.first,path,models,probes) if defs.one?
        consumers[key] = ArrayConsumers.edge(klass,defs.first,path) if defs.one?
        graph[key] = (defs.one? && lower(klass,defs.first,path,models,evidence,probes,rejections)) ||
          Inference::Equation.new([],[],[[:unsupported,key]])
      end
    end
    answers = Inference::ResultGraph.new(graph).solve
    projections.compact.each do |key,edge|
      evidence << edge.merge(key:key)
      answer = CollectionMap.project(edge,answers)
      answers[key] = answer if answer
    end
    ArrayConsumers.propagate(consumers,answers,evidence,projections:projections)
    # Carry gaps through transformations without copying the producer's
    # value type. A mapped element is not itself an array.
    blockers = {}
    transforms = projections.compact.merge(consumers.compact)
    graph.each do |key,eq|
      edge = transforms[key]
      blockers[key] = if answers[key].settled?
        Inference::Equation.new(["known"],[],[])
      elsif answers[key].gaps.any? { _1.first == :no_normal_exit }
        Inference::Equation.new([],[],[[:no_normal_exit,key]])
      elsif edge
        dep = edge[:dep]
        if answers[dep]&.settled?
          Inference::Equation.new([],[],[[:unsupported_transform,key]])
        else
          Inference::Equation.new([],[dep],[])
        end
      else
        eq
      end
    end
    impact = Hash.new { |h,k| h[k] = [] }
    Inference::ResultGraph.new(blockers).solve.each do |key,answer|
      next if answers[key].settled?
      answer.gaps.each { impact[_1] << key }
    end
    causes = impact.filter_map do |(kind,key),affected|
      next unless kind == :unsupported && rejections.key?(key)
      rejections.fetch(key).merge(root:key,affected:)
    end
    {answers:,causes:,impact:impact.to_a,evidence:,sources:,digest:,verified:false,
      requires:"exact receiver classes, unchanged loaded sources, normal returns, standard nil?, consistent proxy dispatch and association readers, no nil dispatch extension"}
  end
end
