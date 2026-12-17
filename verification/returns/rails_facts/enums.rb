# frozen_string_literal: true

module RailsFacts
  class Enums
    attr_reader :rows, :readers

    def initialize(db,boot,disabled)
      @db, @boot, @disabled = db,boot,disabled
      @rows, @readers = [], {}
      db.models.each do |owner,m|
        calls = m[:body].grep(Prism::CallNode)
        sites = [[m[:site][:path],calls]]
        calls.select { _1.name == :include && !_1.receiver }.each do |include_call|
          include_call.arguments.arguments.each do |arg|
            ref = db.concerns["#{owner}::#{arg.slice}"] || db.concerns[arg.slice]
            next unless ref
            path, body = ref
            body.select { _1.name == :included && Prism::BlockNode === _1.block }.each do |block|
              sites << [path,block.block.body.body.grep(Prism::CallNode)]
            end
          end
        end
        sites.each do |path,body|
          body.each { |c| register(owner,c,path) if c.name == :enum && !c.receiver }
        end
      end
    end

    def register(owner,call,path)
      key, values = call.arguments.arguments
      key = @db.literal(key)
      return unless key && @boot.dig(owner,"types",key) == "ActiveRecord::Enum::EnumType"
      if Prism::CallNode === values && values.name == :index_by && values.block&.slice == "&:itself"
        values = values.receiver
      end
      return unless Prism::ArrayNode === values
      labels = values.elements.map { @db.literal(_1) }
      return unless labels == @boot.dig(owner,"enums",key) && labels.all? { /\A[a-z_]\w*\z/.match?(_1) }
      deps = ["enum","#{owner}.#{key}"]
      return if (@disabled & deps).any?
      options = @db.options(call)
      return if options.values.include?(:dynamic)
      evidence = {site: @db.site(path,call), owner:, key:, labels:, deps:, verified: false,
                  assumes: "assignment restricted to registered labels, stored values and nil"}
      @readers[[owner,key]] = evidence unless options["validate"]
      labels.each do |label|
        prefix = options["prefix"]
        suffix = options["suffix"]
        stem = [prefix == true ? key : prefix,label,suffix == true ? key : suffix].select { String === _1 }.join("_")
        types = {}
        unless options["instance_methods"] == false
          types["#{stem}?"] = "bool"
          types["#{stem}!"] = "true"
        end
        unless options["scopes"] == false
          types["self.#{stem}"] = types["self.not_#{stem}"] = "::#{owner}::ActiveRecord_Relation"
        end
        types.each do |method,type|
          runtime = @boot.dig(owner,"methods",method)
          valid = if method.start_with?("self.")
                    runtime && runtime["file"] == "active_record/scoping/named.rb" && runtime["original"] == method.delete_prefix("self.")
                  else
                    runtime && runtime["owner_class"] == "ActiveRecord::Enum::EnumMethods" && runtime["file"] == "active_record/enum.rb"
                  end
          @rows << evidence.merge(label:, method:, type: valid ? type : nil, runtime:)
        end
      end
    end

    def write(dest)
      text = rows.select { _1[:type] }.group_by { _1[:owner] }.map do |owner,entries|
        body = entries.map { |entry| "  def #{entry[:method]}: () -> #{entry[:type]}" }
        "class ::#{owner}\n#{body.join("\n")}\nend\n"
      end.join
      RBS::Parser.parse_signature(text)
      File.write("#{dest}/enums.rbs",text)
      File.write("#{dest}/enums.json",JSON.pretty_generate(rows))
    end
  end
end
