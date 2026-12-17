# frozen_string_literal: true

require_relative "generic_overlay"
require_relative "derive"
require "tmpdir"
Dir.mktmpdir do |dir|
  Dir.mkdir("#{dir}/db")
  Dir.mkdir("#{dir}/app")
  File.write("#{dir}/db/schema.rb","")
  File.write("#{dir}/app/card.rb","Card = Data.define(:title)")
  product = JSON.parse(JSON.generate(RailsFacts::Products.emit(RailsFacts::Catalog.new(dir),[]).first))
  text = <<~RBS
    class ::Card < ::Data
      def title: () ?{ (?) -> untyped } -> untyped
      def self.new: (untyped title) ?{ (?) -> untyped } -> instance
                  | (title: untyped) ?{ (?) -> untyped } -> instance
      def self.`[]`: (untyped title) ?{ (?) -> untyped } -> instance
                  | (title: untyped) ?{ (?) -> untyped } -> instance
      def extra: () -> ::String
    end
  RBS
  files = {"card.rbs" => text}
  _,result = RailsFacts::GenericOverlay.adapt(files,product)
  raise unless result.include?("::Card[Field0]") && result.include?("def extra: () -> ::String")
  raise if RailsFacts::GenericOverlay.adapt(files.merge("other.rbs"=>"type item = ::Card"),product)
  raise if RailsFacts::GenericOverlay.adapt({"card.rbs"=>text.sub("-> untyped\n","-> ::String\n")},product)
end
