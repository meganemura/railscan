class ClassList
  LIBS=%w[net-http net-protocol timeout socket openssl].freeze
  def initialize(base)
    loader=RBS::EnvironmentLoader.new
    LIBS.each{|lib|loader.add(library:lib)}
    loader.add(path:Pathname("#{base}/sig"))
    env=RBS::Environment.from_loader(loader).resolve_type_names
    @builder=RBS::DefinitionBuilder.new(env:env).ancestor_builder
    @names=env.class_decls.keys.to_h{|n|[n.to_s,n]}
  end

  def analyze(x,owner)
    return unless Prism::CallNode===x && x.name==:freeze && !x.arguments && !x.block &&
      !x.safe_navigation? && Prism::ArrayNode===x.receiver && !x.receiver.elements.empty?
    chains={}
    classes=x.receiver.elements.map do |c|
      return unless Prism::ConstantReadNode===c || Prism::ConstantPathNode===c
      raw=c.full_name
      return unless raw
      candidates=raw.start_with?("::") ? [raw] : ["#{owner}::#{raw}","::#{raw}"]
      hits=candidates.select{|s|@names.key?(s)}
      return unless hits.one?
      name=hits.first
      chain=@builder.instance_ancestors(@names.fetch(name)).ancestors.map{|a|a.name.to_s}
      return unless chain.include?("::Exception")
      chains[name]=chain
      name
    end
    ty="::Array["+classes.map{|n|"singleton(#{n})"}.join(" | ")+"]"
    {kind: :exception_classes,inferred:ty,classes:classes,active:chains.keys,frozen:true,
     chains:chains,libs:LIBS,rbs:RBS::VERSION}
  end
end
