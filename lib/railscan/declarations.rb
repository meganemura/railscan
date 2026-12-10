# frozen_string_literal: true
# rbs_inline: enabled

require "rbs"
require_relative "inputs"

module Railscan
  # What the signatures outside sig/railscan/ already declare, by class or
  # module name: that it is declared, its type parameters, whether a
  # declaration names its superclass or a self type, and each member. What is
  # declared here wins: railscan writes none of it. It reads RBS and never
  # Ruby. The app's own signature files are the .rbs files under sig/ outside
  # sig/railscan/, and it parses them itself; the library signatures come as
  # the loaders Project builds from the Steepfile.
  class Declarations
    # A signature file that does not parse. Writing past it would declare
    # what it may already declare a second time.
    class Invalid < StandardError; end

    # The app's own signature files under the app root, in path order.
    # @rbs root: String
    #: (String) -> Array[String]
    def self.app_files(root)
      Dir.glob(Inputs::APP_SIGNATURES, base: root).reject { _1.start_with?(Inputs::OUTPUT) }.sort
    end

    # Parses the app's own signature files first, so that one that does not
    # parse stops railscan before it reads the libraries.
    # @rbs root: String
    # @rbs libraries: Array[RBS::EnvironmentLoader]
    #: (String, Array[RBS::EnvironmentLoader]) -> Declarations
    def self.read(root, libraries)
      declarations = new
      app_files(root).each do |path|
        buffer = RBS::Buffer.new(name: Pathname(path), content: File.read(File.join(root, path), encoding: "UTF-8"))
        declarations.add(parse(buffer), app: true)
      end
      libraries.each do |loader|
        loader.each_signature { |_source, _path, _buffer, decls, _dirs| declarations.add(decls) }
      rescue RBS::BaseError => e
        raise Invalid, e.message
      end
      declarations
    end

    # @rbs buffer: RBS::Buffer
    #: (RBS::Buffer) -> Array[RBS::AST::Declarations::t]
    def self.parse(buffer)
      RBS::Parser.parse_signature(buffer)[2]
    rescue RBS::ParsingError => e
      raise Invalid, "#{buffer.name} does not parse: #{e.message}"
    end

    # Each class or module as all of its declarations together say: its
    # type parameters, whether one names a superclass or a self type, and
    # its members.
    def initialize #: void
      @entries = {} #: Hash[String, Hash[Symbol, untyped]]
      @app_methods = Set.new #: Set[String]
    end

    # app says the declarations come from the app's own signature files.
    # @rbs decls: Array[RBS::AST::Declarations::t]
    # @rbs app: bool
    #: (Array[RBS::AST::Declarations::t], ?app: bool) -> self
    def add(decls, app: false)
      decls.each { walk(_1, RBS::Namespace.root) }
      decls.each { collect_methods(_1) } if app
      self
    end

    # Whether one of the app's own signature files declares an instance
    # method of the name anywhere: in a class, a module, or an interface.
    # @rbs name: String
    #: (String) -> bool
    def app_method?(name) = @app_methods.include?(name)

    # @rbs name: String
    #: (String) -> bool
    def declared?(name) = @entries.key?(name)

    # The type parameters as RBS spells them, such as "out T < Integer".
    # @rbs name: String
    #: (String) -> Array[String]
    def type_params(name) = @entries.dig(name, :type_params) || []

    # @rbs name: String
    #: (String) -> bool
    def superclass?(name) = @entries.dig(name, :superclass) || false

    # @rbs name: String
    #: (String) -> bool
    def self_type?(name) = @entries.dig(name, :self_type) || false

    # Whether the class or module declares the member: an :instance or a
    # :singleton method (an attribute or an alias declares its methods), or
    # a :constant.
    # @rbs name: String
    # @rbs kind: Symbol
    # @rbs member: String
    #: (String, Symbol, String) -> bool
    def member?(name, kind, member) = @entries.dig(name, :members)&.include?([kind, member]) || false

    private

    # @rbs decl: untyped
    #: (untyped) -> void
    def collect_methods(decl)
      case decl
      when RBS::AST::Members::MethodDefinition
        @app_methods << decl.name.to_s unless decl.kind == :singleton
      when RBS::AST::Members::AttrReader, RBS::AST::Members::AttrWriter, RBS::AST::Members::AttrAccessor
        name = decl.name.to_s
        @app_methods << name unless decl.kind == :singleton || decl.is_a?(RBS::AST::Members::AttrWriter)
        @app_methods << "#{name}=" unless decl.kind == :singleton || decl.is_a?(RBS::AST::Members::AttrReader)
      when RBS::AST::Members::Alias
        @app_methods << decl.new_name.to_s unless decl.kind == :singleton
      when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module, RBS::AST::Declarations::Interface
        decl.members.each { collect_methods(_1) }
      end
    end

    # @rbs name: RBS::TypeName
    #: (RBS::TypeName) -> Hash[Symbol, untyped]
    def entry(name)
      params = [] #: Array[String]
      @entries[name.to_s.delete_prefix("::")] ||= { type_params: params, superclass: false, self_type: false, members: Set.new }
    end

    # @rbs decl: untyped
    # @rbs namespace: RBS::Namespace
    #: (untyped, RBS::Namespace) -> void
    def walk(decl, namespace)
      case decl
      when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
        name = decl.name.with_prefix(namespace)
        entry = entry(name)
        entry[:type_params] = decl.type_params.map(&:to_s) unless decl.type_params.empty?
        entry[:superclass] ||= decl.is_a?(RBS::AST::Declarations::Class) && !decl.super_class.nil?
        entry[:self_type] ||= decl.is_a?(RBS::AST::Declarations::Module) && !decl.self_types.empty?
        decl.members.each { member(entry, _1, name.to_namespace) }
      when RBS::AST::Declarations::ClassAlias, RBS::AST::Declarations::ModuleAlias
        entry(decl.new_name.with_prefix(namespace))
      when RBS::AST::Declarations::Constant
        name = decl.name.with_prefix(namespace)
        entry(name.namespace.to_type_name)[:members] << [:constant, name.name.to_s] unless name.namespace.empty?
      end
    end

    # @rbs entry: Hash[Symbol, untyped]
    # @rbs member: untyped
    # @rbs namespace: RBS::Namespace
    #: (Hash[Symbol, untyped], untyped, RBS::Namespace) -> void
    def member(entry, member, namespace)
      members = entry[:members] #: Set[[Symbol, String]]
      case member
      when RBS::AST::Members::MethodDefinition
        kinds = member.kind == :singleton_instance ? %i[instance singleton] : [member.kind]
        kinds.each { members << [_1, member.name.to_s] }
      when RBS::AST::Members::AttrReader, RBS::AST::Members::AttrWriter, RBS::AST::Members::AttrAccessor
        name = member.name.to_s
        members << [member.kind, name] unless member.is_a?(RBS::AST::Members::AttrWriter)
        members << [member.kind, "#{name}="] unless member.is_a?(RBS::AST::Members::AttrReader)
      when RBS::AST::Members::Alias
        members << [member.kind, member.new_name.to_s]
      when RBS::AST::Declarations::Constant
        members << [:constant, member.name.name.to_s] if member.name.namespace.empty?
        walk(member, namespace) unless member.name.namespace.empty?
      when RBS::AST::Declarations::Base
        walk(member, namespace)
      end
    end
  end
end
