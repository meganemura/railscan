# frozen_string_literal: true
# rbs_inline: enabled

require "digest"
require "fileutils"
require "json"
require "rbs"
require_relative "inputs"

module Railscan
  # What the signatures outside sig/railscan/ already declare, by class or
  # module name: that it is declared, its type parameters, whether a
  # declaration names its superclass or a self type, and each member. What is
  # declared here wins: railscan writes none of it. It reads RBS and never
  # Ruby. The app's own signature files are the .rbs files under sig/ outside
  # sig/railscan/, and it parses them itself; the library signatures come as
  # the loaders Project builds from the Steepfile, and it reads their files
  # itself too, so that it knows each one it read.
  class Declarations
    # A signature file that does not parse. Writing past it would declare
    # what it may already declare a second time.
    class Invalid < StandardError; end

    # How the cache spells a member's kind.
    KINDS = { "instance" => :instance, "singleton" => :singleton, "constant" => :constant }.freeze #: Hash[String, Symbol]

    # The app's own signature files under the app root, in path order.
    # @rbs root: String
    #: (String) -> Array[String]
    def self.app_files(root)
      Dir.glob(Inputs::APP_SIGNATURES, base: root).reject { _1.start_with?(Inputs::OUTPUT) }.sort
    end

    # Parses the app's own signature files first, so that one that does not
    # parse stops railscan before it reads the libraries. Parsing the library
    # files is most of the time a read takes, so with a cache path the
    # library part comes from the cache when its key still matches. The app's
    # own files are parsed every time: they change between two runs.
    # @rbs root: String
    # @rbs libraries: Array[RBS::EnvironmentLoader]
    # @rbs cache: String?
    #: (String, Array[RBS::EnvironmentLoader], ?cache: String?) -> Declarations
    def self.read(root, libraries, cache: nil)
      declarations = new
      app_files(root).each do |path|
        buffer = RBS::Buffer.new(name: Pathname(path), content: File.read(File.join(root, path), encoding: "UTF-8"))
        declarations.add(parse(buffer), app: true)
      end
      declarations.absorb(library(libraries, cache))
    end

    # What the library files declare, from the cache when the files are the
    # ones it was written from.
    # @rbs libraries: Array[RBS::EnvironmentLoader]
    # @rbs cache: String?
    #: (Array[RBS::EnvironmentLoader], String?) -> Hash[String, Hash[Symbol, untyped]]
    def self.library(libraries, cache)
      files = library_files(libraries)
      key = key_of(files)
      cached = cache && cached(cache, key)
      return cached if cached

      library = new
      files.each { |path, content| library.add(parse(RBS::Buffer.new(name: path, content: content))) }
      store(cache, key, library.entries) if cache
      library.entries
    end

    # Each library file with its text, in the order each loader's own
    # each_signature reads them: by directory, then by path, each file once
    # per loader. Reading them here rather than through each_signature is
    # what lets the cache key name every file a read depends on.
    # @rbs libraries: Array[RBS::EnvironmentLoader]
    #: (Array[RBS::EnvironmentLoader]) -> Array[[Pathname, String]]
    def self.library_files(libraries)
      libraries.flat_map do |loader|
        seen = Set.new #: Set[Pathname]
        files = [] #: Array[[Pathname, String]]
        loader.each_dir do |source, dir|
          RBS::FileFinder.each_file(dir, skip_hidden: !source.is_a?(Pathname)) do |path|
            files << [path, path.read(encoding: "UTF-8")] if seen.add?(path)
          end
        end
        files
      end
    end

    # Everything that decides what the library files declare: each file by
    # path and text, in the order they are read; the version of the parser
    # that reads them; and this file, whose code turns them into entries. A
    # change to the collection lock, the Steepfile, or an installed gem's
    # signatures changes the files the loaders find, so it changes the key.
    # @rbs files: Array[[Pathname, String]]
    #: (Array[[Pathname, String]]) -> String
    def self.key_of(files)
      digest = Digest::SHA256.new
      digest << "rbs #{RBS::VERSION}\0#{Digest::SHA256.file(__FILE__).hexdigest}\n"
      files.each { |path, content| digest << "#{path}\0#{Digest::SHA256.hexdigest(content)}\n" }
      digest.hexdigest
    end

    # The cached entries, or nil when there are none for this key. A file
    # that does not parse or has the wrong shape is a miss, not an error:
    # the libraries are read again and the file is written over.
    # @rbs path: String
    # @rbs key: String
    #: (String, String) -> Hash[String, Hash[Symbol, untyped]]?
    def self.cached(path, key)
      return unless File.file?(path)

      data = JSON.parse(File.read(path, encoding: "UTF-8"))
      return unless data.is_a?(Hash) && data["key"] == key && data["entries"].is_a?(Hash)

      entries = {} #: Hash[String, Hash[Symbol, untyped]]
      data["entries"].each do |name, entry|
        revived = revive(entry) or return nil
        entries[name] = revived
      end
      entries
    rescue JSON::ParserError
      nil
    end

    # One entry as the cache keeps it, or nil when it is not one.
    # @rbs entry: untyped
    #: (untyped) -> Hash[Symbol, untyped]?
    def self.revive(entry)
      return unless entry.is_a?(Hash)

      params, superclass, self_type, members = entry.values_at("type_params", "superclass", "self_type", "members")
      return unless params.is_a?(Array) && params.all?(String) && [true, false].include?(superclass) && [true, false].include?(self_type)
      return unless members.is_a?(Array) && members.all? { _1.is_a?(Array) && _1.size == 2 && KINDS.key?(_1[0]) && _1[1].is_a?(String) }

      { type_params: params, superclass: superclass, self_type: self_type, members: Set.new(members.map { [KINDS.fetch(_1), _2] }) }
    end

    # Writes the cache beside a .gitignore that keeps the folder out of the
    # app's history: the key names files by their place on this machine. A
    # cache that cannot be written costs the next read its speed only, so a
    # failure to write it never stops railscan.
    # @rbs path: String
    # @rbs key: String
    # @rbs entries: Hash[String, Hash[Symbol, untyped]]
    #: (String, String, Hash[String, Hash[Symbol, untyped]]) -> void
    def self.store(path, key, entries)
      folder = File.dirname(path)
      FileUtils.mkdir_p(folder)
      ignore = File.join(folder, ".gitignore")
      File.write(ignore, "*\n") unless File.file?(ignore)
      written = entries.transform_values { |entry| entry.merge(members: entry[:members].to_a) }
      scratch = "#{path}.#{Process.pid}"
      File.write(scratch, JSON.generate({ key: key, entries: written }), encoding: "UTF-8")
      File.rename(scratch, path)
    rescue SystemCallError
      nil
    end

    # @rbs buffer: RBS::Buffer
    #: (RBS::Buffer) -> Array[RBS::AST::Declarations::t]
    def self.parse(buffer)
      RBS::Parser.parse_signature(buffer)[2]
    rescue RBS::BaseError => e
      raise Invalid, "#{buffer.name} does not parse: #{e.message}"
    end

    # Each class or module as all of its declarations together say: its
    # type parameters, whether one names a superclass or a self type, and
    # its members.
    def initialize #: void
      @entries = {} #: Hash[String, Hash[Symbol, untyped]]
      @app_methods = Set.new #: Set[String]
    end

    # Each class or module by name: its type parameters, whether a
    # declaration names its superclass or a self type, and its members.
    attr_reader :entries #: Hash[String, Hash[Symbol, untyped]]

    # The instance methods the app's own signature files declare, by name.
    attr_reader :app_methods #: Set[String]

    # Two reads that declare the same things are equal, whichever way each
    # read the library files.
    # @rbs other: untyped
    #: (untyped) -> bool
    def ==(other) = other.is_a?(Declarations) && entries == other.entries && app_methods == other.app_methods

    # Adds the entries of a later read, as if its declarations came after
    # these: a later list of type parameters wins, and the rest add up.
    # @rbs others: Hash[String, Hash[Symbol, untyped]]
    #: (Hash[String, Hash[Symbol, untyped]]) -> self
    def absorb(others)
      others.each do |name, other|
        params = [] #: Array[String]
        entry = @entries[name] ||= { type_params: params, superclass: false, self_type: false, members: Set.new }
        entry[:type_params] = other[:type_params] unless other[:type_params].empty?
        entry[:superclass] ||= other[:superclass]
        entry[:self_type] ||= other[:self_type]
        entry[:members] = entry[:members] | other[:members]
      end
      self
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
