# frozen_string_literal: true
require_relative "job_recursive_exits"

class ReaderExits < JobRecursiveExits
  def initialize(row,positions,names)
    super(row,positions,names.keys)
    @model,@proof = names.fetch(row[:key].last)
  end

  def visit(node)
    return super unless Prism::CallNode === node && !node.safe_navigation? && !node.arguments && !node.block &&
      Prism::LocalVariableReadNode === node.receiver && node.receiver.name == @row[:node].parameters.requireds.first.name
    if node.name == :persisted? && ArrayReader.reached?(@positions,@row[:path],node,"::ActiveRecord::Persistence#persisted?")
      return %w[true false].flat_map { |t| value(node,t,["Rails Persistence#persisted? -> bool"]) }
    end
    if @proof && node.name == :id && ArrayReader.reached?(@positions,@row[:path],node,"#{@model}#id")
      return ["nil","::#{@proof['reads']}"].flat_map { |t| value(node,t,[@proof.to_json]) }
    end
    super
  end

  def self.key_fact(root,element,rows)
    keys = JSON.parse(File.read(ENV.fetch("READER_KEYS")))
    model = element.delete_prefix("::")
    found = keys.select { _1["model"] == model && _1["column"] == "id" }
    return unless found.one?
    key = found.first
    return unless key.values_at("adapter","reader","tag","reads") == ["TypedId::Type","id_class","integer","#{model}::Id"]
    return unless key["cast_file"] == key["path"] && key["cast_sha"] == key["sha"]
    return unless rows.any? { _1[:path] == key["path"] && _1[:sha] == key["sha"] }
    files = rows.select { _1[:key].first == element }.map { _1[:path] }.uniq
    return unless files.one?
    src = File.read(File.join(root,files.first))
    return unless src.lines.map(&:strip).include?("Id = Class.new(TypedId)") &&
      src.lines.map(&:strip).grep(/^attribute :id\b/) == ["attribute :id, Id.type"]
    key.merge("requires"=>"same locked adapter, ordinary cast/deserialize only, no override, nil before persistence",
              "model_sha"=>Digest::SHA256.hexdigest(src))
  end
end
