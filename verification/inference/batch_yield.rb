# frozen_string_literal: true
require_relative "batch_multi"
require_relative "memo_yields"

module BatchYield
  module_function

  def attributes(source,owner)
    tree = Prism.parse(source)
    return unless tree.success?
    classes = tree.value.statements.body.grep(Prism::ClassNode).select { "::#{_1.name}" == owner }
    return unless classes.one?
    entries = {}
    classes.first.body.body.grep(Prism::CallNode).each do |n|
      next unless n.name == :attribute && !n.receiver
      args = n.arguments&.arguments
      return unless args && Prism::SymbolNode === args.first
      name = "#{args.first.unescaped}=".to_sym
      return if entries.key?(name)
      next unless args.size == 2 && Prism::SymbolNode === args.last && !n.block
      type = {"integer"=>"::Integer?","string"=>"::String?"}[args.last.unescaped]
      entries[name] = [type,n.location.start_line] if type
    end
    entries
  end

  # Schema and macro hypotheses, deliberately separate from boot replay.
  def join(client,yields,model,producer_source,schema,table)
    return unless yields && yields.dig(:entry,:client) == Digest::SHA256.hexdigest(client)
    cols = BatchSchema.columns(schema,table) or return
    ast = Prism.parse(producer_source)
    return unless ast.success?
    BatchMulti.sites(client).filter_map do |plan|
      site = plan[:loop_call].message_loc.start_offset
      matching = yields.fetch(:sites).select { |offset,method,_| offset == site && method == :each }
      next unless matching.one?
      element = matching.first.last
      attrs = attributes(model,element) or next
      producer = plan[:producer]
      owner = producer.receiver.name
      classes = ast.value.statements.body.grep(Prism::ClassNode).select { _1.name == owner }
      next unless classes.one?
      methods = classes.first.body.body.grep(Prism::DefNode).select { _1.name == producer.name && _1.receiver }
      next unless methods.one?
      hypothesis = BatchSchema.hypothesis(methods.first,owner.to_s,cols) or next
      transfer = BatchAssign.transfer(plan[:assignment],hypothesis[:lookup]) or next
      writes = transfer[:writes].map do |offset,_,writer,operand|
        domain,line = attrs[writer]
        {offset:,element:,writer:,operand:,domain:,line:,same:domain == operand}
      end
      {element:,site:,writes:,producer:hypothesis,guard:yields[:guard],empty:yields[:empty],
       hashes:[client,model,producer_source,schema].map { Digest::SHA256.hexdigest(_1) },
       boot:nil,verified:false,requires:[yields[:requires],transfer[:requires],hypothesis[:requires],
         "ordinary nullable virtual attributes, exact reader and setter dispatch, no callback or normalization override"]}
    end
  end
end
