# frozen_string_literal: true
# rbs_inline: enabled

require "json"
require "rbs"
require_relative "inputs"

module Railscan
  # What Reflect read from a booted app, as typed values. JSON from
  # .railscan/facts.json is parsed and checked here, once; everything after
  # trusts these types and never loads Rails.
  Facts = Data.define(
    :rails, #: String
    :inputs, #: Inputs
    :abstract_classes, #: Array[Facts::AbstractClass]
    :models #: Array[Facts::Model]
  )

  class Facts
    # The facts format. A change that an older railscan cannot read raises it.
    FORMAT = 1 #: Integer

    # The JSON is not facts this railscan can read.
    class Invalid < StandardError; end

    # An abstract class of the app, which models inherit from.
    AbstractClass = Data.define(
      :name, #: String
      :superclass #: String
    )

    # One column. reads is what a read returns and writes what an assignment
    # or a query condition accepts, both as RBS; nil when untyped says why.
    Attribute = Data.define(
      :name, #: String
      :null, #: bool
      :reads, #: String?
      :writes, #: String?
      :type, #: String
      :untyped #: String?
    )

    # model is nil when railscan cannot name the model it holds; the model's
    # untyped list says why. ids is the ids reader of a collection.
    Association = Data.define(
      :name, #: String
      :macro, #: String
      :model, #: String?
      :foreign_key, #: String | Array[String]
      :optional, #: bool
      :scoped, #: bool
      :collection, #: bool
      :ids #: String?
    )

    # plural is the class method that returns the mapping.
    Enum = Data.define(
      :attribute, #: String
      :plural, #: String
      :values, #: Array[String]
      :prefix, #: String?
      :suffix, #: String?
      :scopes, #: bool
      :instance_methods #: bool
    )

    # Something railscan leaves untyped, why, and what the app can do about it.
    Untyped = Data.define(
      :subject, #: String
      :reason, #: String
      :fix #: String?
    )

    # One model. accessors are methods it answers with no declared type, such
    # as the keys of a store; untyped says why each is so.
    Model = Data.define(
      :name, #: String
      :superclass, #: String
      :table, #: String
      :primary_key, #: String | Array[String] | nil
      :path, #: String
      :attributes, #: Array[Attribute]
      :aliases, #: Hash[String, String]
      :associations, #: Array[Association]
      :enums, #: Array[Enum]
      :scopes, #: Array[String]
      :accessors, #: Array[String]
      :untyped #: Array[Untyped]
    )

    class Model
      #: () -> Attribute?
      def key_attribute
        key = primary_key
        attributes.find { _1.name == key } if key.is_a?(String)
      end
    end

    # @rbs text: String
    #: (String) -> Facts
    def self.parse(text)
      Reader.new(JSON.parse(text), "facts").facts
    rescue JSON::ParserError => e
      raise Invalid, "facts: not JSON (#{e.message.lines.first&.strip})"
    end

    # @rbs path: String
    #: (String) -> Facts
    def self.load(path) = parse(File.read(path, encoding: "UTF-8"))

    #: () -> Hash[Symbol, untyped]
    def to_h
      {
        railscan: FORMAT,
        rails: rails,
        inputs: inputs.to_h,
        abstract_classes: abstract_classes.map(&:to_h),
        models: models.map do |model|
          model.to_h.merge(
            attributes: model.attributes.map { _1.to_h.compact.merge(reads: _1.reads, writes: _1.writes) },
            associations: model.associations.map(&:to_h),
            enums: model.enums.map(&:to_h),
            untyped: model.untyped.map(&:to_h)
          )
        end
      }
    end

    #: () -> String
    def to_json = "#{JSON.pretty_generate(to_h)}\n"

    #: (String) -> Model?
    def model(name) = models.find { _1.name == name }

    # Reads one JSON value against the shape, and names the place that does
    # not fit, such as facts.models[2].attributes[0].reads.
    class Reader
      # @rbs value: untyped
      # @rbs at: String
      def initialize(value, at) #: void
        @value = value
        @at = at
      end

      #: () -> Facts
      def facts
        format = fetch("railscan", Integer)
        raise Invalid, "#{@at}.railscan: format #{format}, but this railscan reads format #{FORMAT}" unless format == FORMAT

        inputs = self["inputs"]
        files = inputs.fetch("files", Hash)
        Facts.new(
          rails: fetch("rails", String),
          inputs: Inputs.new(
            digest: inputs.fetch("digest", String),
            files: files.to_h { |path, sha| [path, Reader.new(sha, "#{inputs.at}.files[#{path.inspect}]").as(String)] }
          ),
          abstract_classes: each("abstract_classes") { AbstractClass.new(name: _1.fetch("name", String), superclass: _1.fetch("superclass", String)) },
          models: each("models") { _1.model }
        )
      end

      #: () -> Model
      def model
        Model.new(
          name: fetch("name", String),
          superclass: fetch("superclass", String),
          table: fetch("table", String),
          primary_key: key,
          path: fetch("path", String),
          attributes: each("attributes") { _1.attribute },
          aliases: fetch("aliases", Hash).to_h { |name, target| [name, Reader.new(target, "#{@at}.aliases.#{name}").as(String)] },
          associations: each("associations") { _1.association },
          enums: each("enums") { _1.enum },
          scopes: each("scopes") { _1.as(String) },
          accessors: each("accessors") { _1.as(String) },
          untyped: each("untyped") { Untyped.new(subject: _1.fetch("subject", String), reason: _1.fetch("reason", String), fix: _1.optional("fix", String)) }
        )
      end

      #: () -> Attribute
      def attribute
        Attribute.new(
          name: fetch("name", String),
          null: boolean("null"),
          reads: rbs("reads"),
          writes: rbs("writes"),
          type: fetch("type", String),
          untyped: optional("untyped", String)
        )
      end

      #: () -> Association
      def association
        Association.new(
          name: fetch("name", String),
          macro: fetch("macro", String),
          model: optional("model", String),
          foreign_key: self["foreign_key"].string_or_strings,
          optional: boolean("optional"),
          scoped: boolean("scoped"),
          collection: boolean("collection"),
          ids: optional("ids", String)
        )
      end

      #: () -> Enum
      def enum
        Enum.new(
          attribute: fetch("attribute", String),
          plural: fetch("plural", String),
          values: each("values") { _1.as(String) },
          prefix: optional("prefix", String),
          suffix: optional("suffix", String),
          scopes: boolean("scopes"),
          instance_methods: boolean("instance_methods")
        )
      end

      attr_reader :at #: String

      # @rbs key: String
      #: (String) -> Reader
      def [](key)
        hash = as(Hash) #: Hash[String, untyped]
        raise Invalid, "#{@at}.#{key}: missing" unless hash.key?(key)

        Reader.new(hash[key], "#{@at}.#{key}")
      end

      # @rbs [T] key: String
      # @rbs klass: Class
      #: [T] (String, Class) -> T
      def fetch(key, klass) = self[key].as(klass)

      # A key that may be absent or null.
      # @rbs [T] key: String
      # @rbs klass: Class
      #: [T] (String, Class) -> T?
      def optional(key, klass)
        hash = as(Hash) #: Hash[String, untyped]
        hash[key].nil? ? nil : Reader.new(hash[key], "#{@at}.#{key}").as(klass)
      end

      # @rbs key: String
      #: (String) -> bool
      def boolean(key)
        value = self[key].value
        raise Invalid, "#{@at}.#{key}: expected true or false, got #{value.inspect}" unless value == true || value == false

        value
      end

      # An RBS type, checked by RBS's own parser so a bad declaration in
      # config/railscan.rb is named here and not as a broken signature later.
      # @rbs key: String
      #: (String) -> String?
      def rbs(key)
        type = optional(key, String) #: String?
        return nil if type.nil?

        RBS::Parser.parse_type(type, require_eof: true)
        type
      rescue RBS::ParsingError => e
        raise Invalid, "#{@at}.#{key}: #{type.inspect} is not an RBS type (#{e.message})"
      end

      # @rbs [T] key: String
      # @rbs &block: (Reader) -> T
      #: [T] (String) { (Reader) -> T } -> Array[T]
      def each(key, &block)
        reader = self[key]
        list = reader.as(Array) #: Array[untyped]
        list.each_with_index.map { |item, index| block.call(Reader.new(item, "#{reader.at}[#{index}]")) }
      end

      #: () -> (String | Array[String] | nil)
      def key
        reader = self["primary_key"]
        reader.value.nil? ? nil : reader.string_or_strings
      end

      #: () -> (String | Array[String])
      def string_or_strings
        return @value if @value.is_a?(String)

        list = as(Array) #: Array[untyped]
        list.each_with_index.map { |item, index| Reader.new(item, "#{@at}[#{index}]").as(String) }
      end

      attr_reader :value #: untyped

      # @rbs klass: Class
      #: (Class) -> untyped
      def as(klass)
        raise Invalid, "#{@at}: expected #{klass.name&.downcase}, got #{@value.inspect}" unless @value.is_a?(klass)

        @value
      end
    end
  end
end
