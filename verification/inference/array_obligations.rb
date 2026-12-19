# frozen_string_literal: true
require "json"
require_relative "array_context"

module ArrayObligations
  module_function

  def site(path,digest,node)
    loc = node.location
    [path,digest,{"line"=>loc.start_line,"column"=>loc.start_column},
      {"line"=>loc.end_line,"column"=>loc.end_column},node.name.to_s]
  end

  # Syntax-only request. Never synthesize a boot receipt from source.
  def scan(path,source)
    tree = Prism.parse(source)
    raise unless tree.success?
    digest = Digest::SHA256.hexdigest(source)
    defs = []
    bodies = []
    tree.value.breadth_first_search do |node|
      defs << node if Prism::DefNode === node && !node.receiver
      bodies << node if Prism::StatementsNode === node
      false
    end
    bodies.flat_map do |body|
      body.body.each_cons(2).filter_map do |bind,write|
        next unless Prism::LocalVariableWriteNode === bind && Prism::ArrayNode === bind.value
        next unless Prism::MultiWriteNode === write && Prism::CallNode === write.value
        call = write.value
        next if call.receiver
        candidates = defs.select { _1.name == call.name }
        next unless candidates.one?
        target = candidates.first
        next unless target.parameters && CallShape.accepts?(CallShape.shape(target),call)
        pair = ArrayContext.binding_at(body,target,[call.location.start_offset,call.location.end_offset])
        next unless pair
        reads = []
        target.breadth_first_search do |node|
          if Prism::CallNode === node && [:count,:minimum,:maximum,:pluck].include?(node.name)
            reads << site(path,digest,node)
          elsif Prism::ConstantReadNode === node
            reads << site(path,digest,node)
          end
          false
        end
        next unless reads.any? { _1.last == "pluck" }
        {binding:[pair.first.name,pair.last],caller:Digest::SHA256.hexdigest(body.slice),range:[call.location.start_offset,call.location.end_offset],
          candidate:[target.name,Digest::SHA256.hexdigest(target.slice)],call:site(path,digest,call),reads:,
          requires:["same boot target and receiver closure","array binding","relation/column/aggregate contracts",
            "integer constants","ordinary dispatch"],verified:false}
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  ARGV.each { |file| puts JSON.pretty_generate(ArrayObligations.scan(file,File.read(file))) }
end
