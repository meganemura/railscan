require_relative "record_constructor"
src = <<~'SOURCE'
  class Item
    ALL = %w[ one two ].freeze
    attr_reader :name, :tags
    def self.make(attributes)
      new(**attributes)
    end
    def initialize(name:, tags: nil)
      @name = name
      @tags = (tags || ALL) & ALL
    end
  end
SOURCE
def infer(src)
  t = Prism.parse(src)
  raise unless t.success?
  RecordConstructor.readers(t.value.statements.body.first,{"name"=>"::String","tags"=>"::Array[::String]?"},"")
end
raise unless infer(src)=={"name"=>"::String","tags"=>"::Array[::String]"}
raise if infer(src.sub("attr_reader","attr_accessor"))
raise if infer(src.sub("attr_reader","attr_writer :name; attr_reader"))
raise if infer(src.sub("def initialize","def change; @name = nil; end; def initialize"))
raise if infer(src.sub("def initialize","def change; @name ||= 1; end; def initialize"))
raise if infer(src.sub("new(**attributes)","new(name: 0); new(**attributes)"))
raise if infer(src.sub(" & ALL"," & OTHER"))
