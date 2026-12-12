# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Railscan
  # Tells the type checker which class or module the defs of a block
  # define. Steep takes a def in a block as a method of the class or module
  # around the block, but Ruby defines it on the receiver of class_eval:
  # the module ActiveSupport::Concern makes for `class_methods do`, or the
  # class `X = Data.define(:a) do` makes. Steep reads `@implements` in a
  # block as that receiver, and scarp does as Steep does, so this writes
  # the annotation at the end of the line the block opens on, where it
  # moves no line and no column the checker reports. It writes one only
  # for a block that defines a method, for a name known says a signature
  # declares, since the checker stops on a name it cannot find, and only on
  # a line with nothing after `do` but the block's parameters. It is pure:
  # a Ruby text in, the text to check out. It knows Prism and nothing of
  # Steep, Rails, or files.
  module Implements
    # The calls whose block Ruby runs on the class or module they make.
    MAKERS = { "Data" => "define", "Struct" => "new", "Class" => "new", "Module" => "new" }.freeze #: Hash[String, String]

    # The text with the annotations added, or the same text when no block
    # needs one.
    # class_of names the class whose singleton runs the methods of a
    # class_methods block, given the concern: Ruby extends that class with
    # the module the block defines them in. Each method of the block that
    # ends with `end` then says so in a `@type self` on its def line; RBS
    # gives a module no singleton type as its self.
    # @rbs text: String
    # @rbs known: ^(String) -> bool
    # @rbs class_of: ^(String) -> String?
    #: (String, ^(String) -> bool, ?^(String) -> String?) -> String
    def self.annotate(text, known, class_of = ->(_) {})
      return text unless text.include?(" do")

      result = Prism.parse(text)
      return text unless result.success?

      found = [] #: Array[Found]
      walk(result.value, [], found)
      lines = text.lines
      notes = {} #: Hash[Integer, String]
      found.each do |each|
        next unless known.call(each.name) && !notes.key?(each.line)

        if (concern = each.concern)
          # Without its own self, a class method would run on the module
          # and refuse every call to the class, which is worse than what
          # the checker says of the block as it is.
          selfish = class_of.call(concern)
          next unless selfish && known.call(selfish) && each.defs.none?(&:nil?)

          each.defs.each { notes[_1] ||= "@type self: singleton(::#{selfish})" if _1 }
        end
        notes[each.line] = "@implements ::#{each.name}"
      end
      notes.each do |line, note|
        current = lines[line - 1] or next
        ending = current.end_with?("\n") ? "\n" : ""
        lines[line - 1] = "#{current.chomp} # #{note}#{ending}"
      end
      lines.join
    end

    # A block to annotate: the line it opens on, the class or module its
    # defs define, the concern of a class_methods block, and the line of
    # each def where it can take a note of its own, nil where it cannot.
    Found = Data.define(
      :line, #: Integer
      :name, #: String
      :concern, #: String?
      :defs #: Array[Integer?]
    )

    # Each block that needs an annotation, as the line it opens on and the
    # class or module its defs define.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs found: Array[Found]
    #: (Prism::Node, Array[String], Array[Found]) -> void
    def self.walk(node, nesting, found)
      case node
      when Prism::ModuleNode, Prism::ClassNode
        written = node.constant_path
        name = Implements.path(written)
        # `module ::Foo` starts again from the top.
        inner = written.is_a?(Prism::ConstantPathNode) && written.parent.nil? ? [name] : [*nesting, name]
        node.body&.then { walk(_1, inner.compact, found) } if name
        return
      when Prism::CallNode
        if node.receiver.nil? && node.name == :class_methods && node.arguments.nil? && !nesting.empty?
          concern = nesting.join("::")
          block_of(node, "#{concern}::ClassMethods", concern, found)
        end
      when Prism::ConstantWriteNode
        value = node.value
        if value.is_a?(Prism::CallNode) && (receiver = value.receiver).is_a?(Prism::ConstantReadNode) && MAKERS[receiver.name.to_s] == value.name.to_s
          block_of(value, [*nesting, node.name.to_s].join("::"), nil, found)
        end
      end
      node.compact_child_nodes.each { walk(_1, nesting, found) }
    end

    # The block of the call, when it opens with `do` on a line that ends with
    # its parameters, and its body defines a method.
    # @rbs call: Prism::CallNode
    # @rbs name: String
    # @rbs concern: String?
    # @rbs found: Array[Found]
    #: (Prism::CallNode, String, String?, Array[Found]) -> void
    def self.block_of(call, name, concern, found)
      block = call.block
      return unless block.is_a?(Prism::BlockNode) && block.opening == "do" && defines?(block.body)

      opening = block.opening_loc
      rest = opening.slice_lines.byteslice((opening.start_column + 2)..).to_s
      return unless rest.match?(/\A[ \t]*(\|[^|#\n]*\|)?[ \t]*\r?\n?\z/)

      defs = statements(block.body).grep(Prism::DefNode).map { note_line(_1) }
      found << Found.new(line: opening.start_line, name: name, concern: concern, defs: defs)
    end

    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def self.statements(body)
      case body
      when Prism::StatementsNode then body.body
      when Prism::BeginNode then statements(body.statements)
      else []
      end
    end

    # The line of a def that ends with `end`, when nothing follows its
    # parameters there: a note in a comment there is inside the method.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Integer?
    def self.note_line(node)
      return unless node.is_a?(Prism::DefNode) && node.receiver.nil? && node.end_keyword_loc

      head = [node.name_loc, node.rparen_loc, node.parameters&.location].compact.max_by(&:end_offset) or return
      rest = head.slice_lines.byteslice((head.end_column)..).to_s
      rest.match?(/\A[ \t]*\r?\n?\z/) && head.end_line == node.name_loc.start_line ? head.end_line : nil
    end

    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.defines?(body)
      case body
      when Prism::DefNode then body.receiver.nil?
      when Prism::StatementsNode, Prism::BeginNode then body.compact_child_nodes.any? { defines?(_1) }
      else false
      end
    end

    # A constant path as written, nil for one that starts from an
    # expression, which no text alone can name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.path(node)
      case node
      when Prism::ConstantReadNode then node.name.to_s
      when Prism::ConstantPathNode
        parent = node.parent
        return node.name.to_s if parent.nil?

        head = path(parent)
        head && "#{head}::#{node.name}"
      end
    end
  end
end
