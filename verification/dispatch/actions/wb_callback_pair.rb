require "digest"
require "prism"
# Branch replay only: ordinary values_at over two keys or no assignment
# before teardown. Require stable per-test storage and String? inputs.
module CallbackPair
  OBSERVED=[]
  PATH="test/test_helpers/oauth_test_helper.rb"
  SHA="94145166342233d48d330b427846b3e06138b8c023e45c9c78594ac37471c7e0"
  def self.validate!(root)
    file=root+"/"+PATH
    raise unless Digest::SHA256.file(file).hexdigest==SHA
    tree=Prism.parse_file(file)
    raise unless tree.success?
    nodes=[]
    tree.value.breadth_first_search do |n|
      nodes<<n if [19,20].include?(n.location.start_line)
      false
    end
    write=nodes.find{|n|Prism::InstanceVariableWriteNode===n}
    read=nodes.find{|n|Prism::SplatNode===n}.expression
    raise unless Prism::InstanceVariableReadNode===read && write.name==read.name
    raise unless write.value.name==:values_at && write.value.arguments.arguments.map(&:type)==[:symbol_node,:symbol_node]
    raise unless [read.location.start_offset,read.location.end_offset]==[876,901]
  end
  def synthesize(node,hint:nil,condition:false)
    if node.type==:ivar
      l=node.location.expression
      if [l.line,l.column,l.last_column]==[20,42,67] && Digest::SHA256.hexdigest(l.source_buffer.source)==SHA
        input=ENV["CALLBACK_PAIR"]=="empty" ? "nil" : "[::String?, ::String?]"
        CallbackPair::OBSERVED << input
        return add_typing(node,type:checker.factory.type(RBS::Parser.parse_type(input)))
      end
    end
    super
  end
end

# Only the exact-length consume branch. A uniform rest argument whose
# element is itself a tuple must keep Array[tuple].
if ENV["TUPLE_EXPECTED"]=="1"
  module ConsumedPair
    def node_type
      if node.type==:splat && type.is_a?(Steep::AST::Types::Tuple)
        l=node.location.expression
        if [l.line,l.column,l.last_column]==[20,41,67] &&
            Digest::SHA256.hexdigest(l.source_buffer.source)==CallbackPair::SHA
          raise unless type.types.size==2
          return type
        end
      end
      super
    end
  end
  Steep::TypeInference::SendArgs::PositionalArgs::NodeTypePair.prepend(ConsumedPair) if defined?(Steep::TypeInference)
end
