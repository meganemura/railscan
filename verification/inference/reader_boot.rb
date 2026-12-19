# frozen_string_literal: true
require_relative "reader_cycle"
require "json"

module ReaderBoot
  module_function

  def resolve(klass,name)
    klass.instance_method(name)
  rescue NameError
    nil
  end

  def index(facts)
    models = JSON.parse(facts,freeze:true).fetch("models").group_by { _1["name"] }
    [Digest::SHA256.hexdigest(facts).freeze,models.transform_values(&:freeze).freeze].freeze
  end

  def observe(klass,path,facts,indexed:nil)
    source = File.read(path)
    parsed = Prism.parse(source)
    raise unless parsed.success?
    defs = parsed.value.statements.body
    digest = Digest::SHA256.hexdigest(facts)
    indexed = index(facts) unless indexed && indexed.first == digest
    models = indexed.last.fetch(klass.name)
    raise unless models.one?
    columns = models.first.fetch("attributes").group_by { _1["name"] }
    hits = {}
    rejected = []
    defs.each do |fn|
      next unless Prism::StatementsNode === fn.body && fn.body.body.size == 3
      binding_node,_,tail = fn.body.body
      next unless Prism::LocalVariableWriteNode === binding_node
      read = binding_node.value
      next unless ReaderCycle.plain?(read) && ReaderCycle.plain?(tail)
      self_method = resolve(klass,fn.name)
      unless self_method && self_method.owner == klass && self_method.source_location == [path,fn.location.start_line]
        rejected << [fn.name,:definition]
        next
      end
      candidates = columns[read.name.to_s]
      reader = resolve(klass,read.name)
      field = candidates&.one? && candidates.first
      if reader && reader.owner.equal?(klass.send(:generated_attribute_methods)) &&
         field && field["type"].to_s.start_with?("ActiveRecord::","ActiveModel::") &&
         field["reads"]&.match?(/\A::(?:Integer|String)\??\z/)
        hits[read.location.start_offset] = {reader:read.name,field:,owner:reader.owner.name,
          type:field["reads"].delete_suffix("?")+"?"}
      else
        rejected << [fn.name,read.name,reader&.owner&.name]
      end
      target = defs.select { _1.name == tail.name }
      entry = resolve(klass,tail.name)
      if target.one? && entry && entry.owner == klass && entry.source_location == [path,target.first.location.start_line]
        hits[tail.location.start_offset] = {targets:[tail.name],definition:entry.source_location}
      else
        rejected << [fn.name,:tail]
      end
    end
    ReaderCycle.solve(source,hits).merge(rejected:,model:klass.name,facts:digest,
      assumptions:"loaded source unchanged, exact receiver class, standard generated readers with dirty nil allowed")
  end
end
